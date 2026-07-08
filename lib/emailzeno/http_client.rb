# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

module EmailZeno
  # Internal HTTP transport: auth header, retry policy, error mapping.
  # Not part of the public API — use EmailZeno::Client instead.
  #
  # Retry policy (CONTRACT §5, load-bearing):
  #   - GET requests retry on 429 (honoring Retry-After) and 5xx with
  #     exponential backoff, up to max_retries attempts.
  #   - POST requests are NEVER auto-retried, regardless of status or
  #     transport failure. Credit-mutating endpoints must not be resubmitted
  #     blindly — a blind retry after a 503 can double-charge (the server's
  #     503 refund path is best-effort and may already have failed) and a
  #     blind retry on push duplicates ESP writes.
  class HttpClient
    RETRYABLE_STATUSES = [429, 500, 502, 503, 504].freeze

    def initialize(base_url:, api_key:, timeout:, max_retries:, user_agent:)
      @base_uri = URI.parse(base_url)
      @api_key = api_key
      @timeout = timeout
      @max_retries = max_retries
      @user_agent = user_agent || "emailzeno-ruby/#{EmailZeno::VERSION}"
    end

    def get(path, params: nil)
      response = send_request("GET", path, params: params, retryable: true)
      raise_for_error(response)
      safe_json(response)
    end

    # GET that returns the raw net/http response (for non-JSON payloads
    # like CSV export).
    def get_raw(path, params: nil)
      response = send_request("GET", path, params: params, retryable: true)
      raise_for_error(response)
      response
    end

    def post(path, json: nil)
      # Never retryable: credit-mutating / non-idempotent endpoints.
      response = send_request("POST", path, body: json, retryable: false)
      raise_for_error(response)
      safe_json(response)
    end

    private

    def send_request(method, path, params: nil, body: nil, retryable:)
      uri = build_uri(path, params)
      attempts = 0
      max_attempts = retryable ? @max_retries + 1 : 1

      loop do
        attempts += 1
        begin
          response = perform(method, uri, body)
        rescue Net::OpenTimeout, Net::ReadTimeout, Timeout::Error => e
          raise EmailZeno::TimeoutError, e.message if !retryable || attempts >= max_attempts

          sleep(backoff_seconds(attempts))
          next
        rescue StandardError => e
          raise EmailZeno::ConnectionError, e.message if !retryable || attempts >= max_attempts

          sleep(backoff_seconds(attempts))
          next
        end

        code = response.code.to_i
        if retryable && RETRYABLE_STATUSES.include?(code) && attempts < max_attempts
          wait = code == 429 ? parse_retry_after(response) : nil
          sleep(wait || backoff_seconds(attempts))
          next
        end

        return response
      end
    end

    def perform(method, uri, body)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @timeout
      http.read_timeout = @timeout

      request = build_request(method, uri, body)
      http.request(request)
    end

    def build_request(method, uri, body)
      request =
        case method
        when "GET"
          Net::HTTP::Get.new(uri)
        when "POST"
          Net::HTTP::Post.new(uri)
        else
          raise ArgumentError, "unsupported HTTP method: #{method}"
        end

      request["Authorization"] = "Bearer #{@api_key}"
      request["Accept"] = "application/json"
      request["User-Agent"] = @user_agent

      if body
        request["Content-Type"] = "application/json"
        request.body = JSON.generate(body)
      end

      request
    end

    def build_uri(path, params)
      uri = @base_uri.dup
      uri.path = File.join(uri.path, path)
      uri.query = URI.encode_www_form(params.compact) if params && !params.empty?
      uri
    end

    def backoff_seconds(attempt)
      [0.5 * (2**(attempt - 1)), 8.0].min
    end

    def parse_retry_after(response)
      raw = response["Retry-After"]
      return nil if raw.nil?

      Float(raw)
    rescue ArgumentError, TypeError
      nil
    end

    def safe_json(response)
      body = response.body
      return nil if body.nil? || body.empty?

      JSON.parse(body, symbolize_names: true)
    rescue JSON::ParserError
      nil
    end

    def raise_for_error(response)
      code = response.code.to_i
      return if code < 400

      body = safe_json(response)
      message = "EmailZeno API error"
      err_code = nil
      if body.is_a?(Hash)
        message = body[:message] || body[:error] || message
        err_code = body[:code]
      end

      case code
      when 401
        raise EmailZeno::AuthenticationError.new(message, status: code, code: err_code, body: body)
      when 402
        required = body.is_a?(Hash) ? body[:required] : nil
        balance = body.is_a?(Hash) ? body[:balance] : nil
        raise EmailZeno::InsufficientCreditsError.new(
          message, status: code, code: err_code, body: body, required: required, balance: balance
        )
      when 403
        raise EmailZeno::PermissionError.new(message, status: code, code: err_code, body: body)
      when 422
        errors = body.is_a?(Hash) ? body[:errors] : nil
        raise EmailZeno::ValidationError.new(
          message, status: code, code: err_code, body: body, errors: errors
        )
      when 429
        raise EmailZeno::RateLimitError.new(
          message, status: code, code: err_code, body: body, retry_after: parse_retry_after(response)
        )
      when 503, 504
        raise EmailZeno::ServiceUnavailableError.new(message, status: code, code: err_code, body: body)
      else
        raise EmailZeno::Error.new(message, status: code, code: err_code, body: body)
      end
    end
  end
end
