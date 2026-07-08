# frozen_string_literal: true

module EmailZeno
  # Base exception for all EmailZeno SDK errors. Every API error is raised,
  # never returned. See sdks/CONTRACT.md section 4 for the canonical mapping
  # this module implements.
  class Error < StandardError
    attr_reader :status, :code, :body

    def initialize(message, status: nil, code: nil, body: nil)
      super(message)
      @message = message
      @status = status
      @code = code
      @body = body
    end

    def message
      @message
    end
  end

  # 401 — invalid or missing API key.
  class AuthenticationError < Error; end

  # 402 — account lacks credits for the request.
  class InsufficientCreditsError < Error
    attr_reader :required, :balance

    def initialize(message, status: nil, code: nil, body: nil, required: nil, balance: nil)
      super(message, status: status, code: code, body: body)
      @required = required
      @balance = balance
    end
  end

  # 403 — the API key lacks a required permission (e.g. code: "missing_permission").
  class PermissionError < Error; end

  # 422 — request failed server-side validation.
  class ValidationError < Error
    attr_reader :errors

    def initialize(message, status: nil, code: nil, body: nil, errors: nil)
      super(message, status: status, code: code, body: body)
      @errors = errors || {}
    end
  end

  # 429 — rate limit exceeded.
  class RateLimitError < Error
    attr_reader :retry_after

    def initialize(message, status: nil, code: nil, body: nil, retry_after: nil)
      super(message, status: status, code: code, body: body)
      @retry_after = retry_after
    end
  end

  # 503/504 — engine/SMTP unavailable, or upstream timeout.
  class ServiceUnavailableError < Error; end

  # Client-side transport/read timeout exceeded.
  class TimeoutError < Error
    def initialize(message = "Request timed out")
      super(message)
    end
  end

  # Transport/connection failure (DNS, TCP refused, TLS, etc).
  class ConnectionError < Error
    def initialize(message = "Connection failed")
      super(message)
    end
  end
end
