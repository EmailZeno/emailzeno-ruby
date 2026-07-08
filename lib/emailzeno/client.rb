# frozen_string_literal: true

require "emailzeno/http_client"
require "emailzeno/autoresponders"

module EmailZeno
  # Client for the EmailZeno bulk SMTP email verification API.
  #
  # api_key - Your EmailZeno API key (ec_live_... or ec_test_...).
  # base_url - API base URL. Must be https:// unless allow_insecure: true.
  # timeout - Per-request timeout in seconds for standard requests.
  # bulk_timeout - Per-request timeout in seconds for verify_bulk (test-mode
  #   bulk calls inline synchronous verification and can take longer than a
  #   standard request).
  # max_retries - Max retry attempts for idempotent GET requests only. POST
  #   requests are never auto-retried (see CONTRACT §5).
  # user_agent - Optional custom User-Agent header value.
  # allow_insecure - Set true to permit a non-HTTPS base_url (e.g. local dev
  #   against a plain-HTTP test server).
  #
  # Raises ArgumentError if base_url is not HTTPS and allow_insecure is
  # false, or if api_key is empty.
  class Client
    MAX_BULK_EMAILS = 100_000

    attr_reader :autoresponders

    def initialize(
      api_key,
      base_url: "https://app.emailzeno.com/api",
      timeout: 15,
      bulk_timeout: 60,
      max_retries: 2,
      user_agent: nil,
      allow_insecure: false
    )
      raise ArgumentError, "api_key is required" if api_key.nil? || api_key.empty?

      unless allow_insecure || base_url.start_with?("https://")
        raise ArgumentError,
              "base_url must use https:// (the Bearer key is sent on every request; " \
              "pass allow_insecure: true to override for local development)"
      end

      @base_url = base_url.chomp("/")
      @api_key = api_key
      @timeout = timeout
      @bulk_timeout = bulk_timeout
      @max_retries = max_retries

      @http = HttpClient.new(
        base_url: @base_url, api_key: api_key, timeout: timeout,
        max_retries: max_retries, user_agent: user_agent
      )
      # Separate transport instance for the longer bulk-verify timeout;
      # shares the same underlying transport type/config otherwise.
      @bulk_http = HttpClient.new(
        base_url: @base_url, api_key: api_key, timeout: bulk_timeout,
        max_retries: max_retries, user_agent: user_agent
      )

      @autoresponders = Autoresponders.new(@http)
    end

    # -- Core -----------------------------------------------------------

    # Verify a single email address.
    #
    # Credit-mutating — never auto-retried on failure (CONTRACT §5).
    #
    # Raises EmailZeno::Error on any API error, per the status-code
    # taxonomy in CONTRACT §4.
    def verify(email, deep_probe: false)
      raise ArgumentError, "email must be a non-empty string" if email.nil? || !email.is_a?(String) || email.empty?

      payload = { email: email }
      payload[:deep_probe] = true if deep_probe
      data = @http.post("/v1/verify", json: payload)
      Models::VerifyResult.from_hash(data)
    end

    # Submit a bulk verification job.
    #
    # emails may be an Array of up to 100,000 addresses, or a CSV string
    # (comma/newline separated) which is split into an array client-side
    # before sending — the server requires an array and rejects a raw
    # string with a 422 (CONTRACT §2).
    #
    # Returns an EmailZeno::Models::BulkJob handle. In live mode this is a
    # queued-job handle (HTTP 202, no results). In test mode (ec_test_
    # keys) the server responds HTTP 200 with inlined results and no
    # job_id — check #test_mode / #results to distinguish (CONTRACT §11).
    #
    # Credit-mutating — never auto-retried on failure (CONTRACT §5).
    #
    # Raises ArgumentError if emails is empty or exceeds 100,000 entries.
    def verify_bulk(emails, deep_probe: false)
      email_list = normalize_emails(emails)
      payload = { emails: email_list }
      payload[:deep_probe] = true if deep_probe
      response = @bulk_http.post("/v1/verify/bulk", json: payload)
      Models::BulkJob.from_hash(response)
    end

    # Fetch job status. The only job-status route available to API keys.
    def get_job(job_id)
      data = @http.get("/v1/jobs/#{job_id}")
      Models::JobStatus.from_hash(data)
    end

    # List jobs, paginated.
    def list_jobs(status: nil, since: nil, page: 1, per_page: 20)
      params = { page: page, per_page: per_page }
      params[:status] = status unless status.nil?
      params[:since] = since unless since.nil?
      data = @http.get("/v1/jobs", params: params)
      Models::Page.from_hash(data)
    end

    # Fetch a page of per-email results for a job — the canonical
    # bulk-results path.
    def get_job_results(job_id, page: 1, per_page: 50)
      data = @http.get("/v1/jobs/#{job_id}/results", params: { page: page, per_page: per_page })
      Models::Page.from_hash(data)
    end

    # Fetch raw CSV export of job results.
    def export_job_results(job_id)
      @http.get_raw("/v1/jobs/#{job_id}/results/export").body
    end

    # Lightweight auth/account check. Does not consume credits.
    def ping
      data = @http.get("/v1/ping")
      data.is_a?(Hash) ? data : {}
    end

    # Account credits, plan, and daily quota. Use this for balance checks.
    def get_usage
      data = @http.get("/v1/usage")
      Models::Usage.from_hash(data)
    end

    # Daily verification + push counts for the last `days` days (1-90).
    def get_usage_series(days: 30)
      raise ArgumentError, "days must be between 1 and 90" unless (1..90).cover?(days)

      data = @http.get("/v1/usage/series", params: { days: days })
      return data if data.is_a?(Array)
      return data[:data] || data[:series] || [] if data.is_a?(Hash)

      []
    end

    # -- Helpers ----------------------------------------------------------

    # Poll get_job until the job reaches a terminal state.
    #
    # Exits on ANY terminal state (completed, failed, cancelled). Returns
    # on completed; raises EmailZeno::Error on failed or cancelled. Always
    # bounded by timeout — a failed job never transitions to completed, so
    # unconditional polling would hang forever; in-flight jobs are also
    # lost on engine restart by design.
    #
    # Raises EmailZeno::Error if the job reaches failed/cancelled, or if
    # timeout elapses before a terminal state is reached.
    def wait_for_job(job_id, poll_interval: 2.0, timeout: 300.0)
      raise ArgumentError, "poll_interval must be positive" unless poll_interval.positive?
      raise ArgumentError, "timeout must be positive" unless timeout.positive?

      deadline = monotonic_now + timeout

      loop do
        job = get_job(job_id)
        return job if job.status == "completed"

        if %w[failed cancelled].include?(job.status)
          raise EmailZeno::Error.new(
            "Job #{job_id} ended with status #{job.status.inspect}",
            code: job.status, body: { job: job }
          )
        end

        remaining = deadline - monotonic_now
        if remaining <= 0
          raise EmailZeno::Error, "Timed out after #{timeout}s waiting for job #{job_id} " \
                                   "(last status: #{job.status.inspect})"
        end

        sleep([poll_interval, remaining].min)
      end
    end

    private

    def normalize_emails(emails)
      email_list =
        if emails.is_a?(String)
          # SDK-side convenience: split a CSV/newline-separated string.
          emails.tr("\n", ",").split(",").map(&:strip).reject(&:empty?)
        else
          Array(emails)
        end

      raise ArgumentError, "emails must not be empty" if email_list.empty?
      raise ArgumentError, "emails must not exceed 100,000 entries" if email_list.length > MAX_BULK_EMAILS

      email_list
    end

    def monotonic_now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
