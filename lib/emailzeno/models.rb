# frozen_string_literal: true

module EmailZeno
  # Job status values that mean "still running" (CONTRACT §3 status vocabulary).
  NON_TERMINAL_STATUSES = %w[queued pending processing].freeze
  # Job status values that mean "done, one way or another".
  TERMINAL_STATUSES = %w[completed failed cancelled].freeze

  module Models
    # Base helper: symbol-keyed and string-keyed hash access, tolerant of
    # missing/unknown fields (forward-compat, and to absorb reduced
    # test-mode response shapes per CONTRACT §11).
    module HashAccess
      module_function

      def fetch(hash, key)
        return nil unless hash.is_a?(Hash)

        hash[key] || hash[key.to_s]
      end
    end

    # A single verification signal (from VerifyResult#signals).
    class Signal
      attr_reader :key, :label, :kind, :detail

      def initialize(key: nil, label: nil, kind: nil, detail: nil)
        @key = key
        @label = label
        @kind = kind
        @detail = detail
      end

      def self.from_hash(data)
        return new(key: data.to_s) unless data.is_a?(Hash)

        new(
          key: HashAccess.fetch(data, :key),
          label: HashAccess.fetch(data, :label),
          kind: HashAccess.fetch(data, :kind),
          detail: HashAccess.fetch(data, :detail)
        )
      end
    end

    # Result of a single-email verification. Exposes both the EmailZeno v1
    # field set and the Emailable-compatible alias fields (additive).
    # Fields beyond the test-mode reduced core (email, status, flags,
    # smtp_code, smtp_message, mx_host, duration_ms, test_mode,
    # credit_charged, credit_skip_reason) are nil-tolerant so a response
    # from an ec_test_ key deserializes cleanly.
    class VerifyResult
      # v1 core
      attr_reader :email, :status, :flags, :smtp_code, :smtp_message, :mx_host, :duration_ms,
                   :quality_score, :quality_band, :mx_provider, :is_free_mailbox, :signals,
                   :credit_charged, :credit_skip_reason
      # Emailable-compat aliases (additive)
      attr_reader :state, :reason, :score, :free, :role, :disposable, :accept_all,
                   :mailbox_full, :smtp_provider, :did_you_mean, :domain, :user, :mx_record,
                   :duration
      # test-mode marker
      attr_reader :test_mode

      def initialize(attrs = {})
        # v1 core
        @email = attrs[:email]
        @status = attrs[:status]
        @flags = attrs[:flags] || []
        @smtp_code = attrs[:smtp_code]
        @smtp_message = attrs[:smtp_message]
        @mx_host = attrs[:mx_host]
        @duration_ms = attrs[:duration_ms]
        @quality_score = attrs[:quality_score]
        @quality_band = attrs[:quality_band]
        @mx_provider = attrs[:mx_provider]
        @is_free_mailbox = attrs[:is_free_mailbox]
        @signals = attrs[:signals] || []
        @credit_charged = attrs[:credit_charged]
        @credit_skip_reason = attrs[:credit_skip_reason]
        # Emailable-compat aliases
        @state = attrs[:state]
        @reason = attrs[:reason]
        @score = attrs[:score]
        @free = attrs[:free]
        @role = attrs[:role]
        @disposable = attrs[:disposable]
        @accept_all = attrs[:accept_all]
        @mailbox_full = attrs[:mailbox_full]
        @smtp_provider = attrs[:smtp_provider]
        @did_you_mean = attrs[:did_you_mean]
        @domain = attrs[:domain]
        @user = attrs[:user]
        @mx_record = attrs[:mx_record]
        @duration = attrs[:duration]
        @test_mode = attrs[:test_mode]
      end

      def self.from_hash(data)
        data = {} unless data.is_a?(Hash)
        signals_raw = HashAccess.fetch(data, :signals) || []
        new(
          email: HashAccess.fetch(data, :email),
          status: HashAccess.fetch(data, :status),
          flags: Array(HashAccess.fetch(data, :flags)),
          smtp_code: HashAccess.fetch(data, :smtp_code),
          smtp_message: HashAccess.fetch(data, :smtp_message),
          mx_host: HashAccess.fetch(data, :mx_host),
          duration_ms: HashAccess.fetch(data, :duration_ms),
          quality_score: HashAccess.fetch(data, :quality_score),
          quality_band: HashAccess.fetch(data, :quality_band),
          mx_provider: HashAccess.fetch(data, :mx_provider),
          is_free_mailbox: HashAccess.fetch(data, :is_free_mailbox),
          signals: signals_raw.map { |s| Signal.from_hash(s) },
          credit_charged: HashAccess.fetch(data, :credit_charged),
          credit_skip_reason: HashAccess.fetch(data, :credit_skip_reason),
          state: HashAccess.fetch(data, :state),
          reason: HashAccess.fetch(data, :reason),
          score: HashAccess.fetch(data, :score),
          free: HashAccess.fetch(data, :free),
          role: HashAccess.fetch(data, :role),
          disposable: HashAccess.fetch(data, :disposable),
          accept_all: HashAccess.fetch(data, :accept_all),
          mailbox_full: HashAccess.fetch(data, :mailbox_full),
          smtp_provider: HashAccess.fetch(data, :smtp_provider),
          did_you_mean: HashAccess.fetch(data, :did_you_mean),
          domain: HashAccess.fetch(data, :domain),
          user: HashAccess.fetch(data, :user),
          mx_record: HashAccess.fetch(data, :mx_record),
          duration: HashAccess.fetch(data, :duration),
          test_mode: HashAccess.fetch(data, :test_mode)
        )
      end

      # True when state == "deliverable".
      def deliverable?
        state == "deliverable"
      end

      # True when state == "risky".
      def risky?
        state == "risky"
      end

      # True when status == "valid".
      def valid?
        status == "valid"
      end
    end

    # Handle returned by verify_bulk (HTTP 202, live mode). In test mode,
    # verify_bulk returns HTTP 200 with inlined results instead of a job
    # handle (CONTRACT §11) — this model accommodates both shapes.
    class BulkJob
      attr_reader :job_id, :id, :email_count, :status, :message, :credits_used, :test_mode,
                   :results

      def initialize(attrs = {})
        @job_id = attrs[:job_id]
        @id = attrs[:id]
        @email_count = attrs[:email_count]
        @status = attrs[:status]
        @message = attrs[:message]
        @credits_used = attrs[:credits_used]
        @test_mode = attrs[:test_mode]
        @results = attrs[:results] || []
      end

      def self.from_hash(data)
        data = {} unless data.is_a?(Hash)
        results_raw = HashAccess.fetch(data, :results) || []
        job_id = HashAccess.fetch(data, :job_id)
        id = HashAccess.fetch(data, :id)
        id = job_id.to_s if id.nil? && !job_id.nil?
        new(
          job_id: job_id,
          id: id,
          email_count: HashAccess.fetch(data, :email_count),
          status: HashAccess.fetch(data, :status),
          message: HashAccess.fetch(data, :message),
          credits_used: HashAccess.fetch(data, :credits_used),
          test_mode: HashAccess.fetch(data, :test_mode),
          results: results_raw.map { |r| VerifyResult.from_hash(r) }
        )
      end
    end

    # Job status from get_job(id) — the jobResource envelope. The API
    # response is enveloped as {"job": {...}}; callers get this model
    # already unwrapped from the "job" key.
    class JobStatus
      attr_reader :id, :status, :total_emails, :processed_emails, :progress_pct, :summary,
                   :queued_at, :started_at, :completed_at, :duration_seconds, :credits_consumed,
                   :error_message, :created_at, :file_upload

      def initialize(attrs = {})
        @id = attrs[:id]
        @status = attrs[:status]
        @total_emails = attrs[:total_emails]
        @processed_emails = attrs[:processed_emails]
        @progress_pct = attrs[:progress_pct]
        @summary = attrs[:summary]
        @queued_at = attrs[:queued_at]
        @started_at = attrs[:started_at]
        @completed_at = attrs[:completed_at]
        @duration_seconds = attrs[:duration_seconds]
        @credits_consumed = attrs[:credits_consumed]
        @error_message = attrs[:error_message]
        @created_at = attrs[:created_at]
        @file_upload = attrs[:file_upload]
      end

      def self.from_hash(data)
        data = {} unless data.is_a?(Hash)
        # Tolerate callers passing either the enveloped {"job": {...}} body
        # or an already-unwrapped job hash.
        job_raw = HashAccess.fetch(data, :job)
        job = job_raw.is_a?(Hash) ? job_raw : data
        new(
          id: HashAccess.fetch(job, :id),
          status: HashAccess.fetch(job, :status),
          total_emails: HashAccess.fetch(job, :total_emails),
          processed_emails: HashAccess.fetch(job, :processed_emails),
          progress_pct: HashAccess.fetch(job, :progress_pct),
          summary: HashAccess.fetch(job, :summary),
          queued_at: HashAccess.fetch(job, :queued_at),
          started_at: HashAccess.fetch(job, :started_at),
          completed_at: HashAccess.fetch(job, :completed_at),
          duration_seconds: HashAccess.fetch(job, :duration_seconds),
          credits_consumed: HashAccess.fetch(job, :credits_consumed),
          error_message: HashAccess.fetch(job, :error_message),
          created_at: HashAccess.fetch(job, :created_at),
          file_upload: HashAccess.fetch(job, :file_upload)
        )
      end

      def terminal?
        TERMINAL_STATUSES.include?(status)
      end
    end

    # Per-email row from get_job_results — same field vocabulary as VerifyResult.
    class JobResultRow
      attr_reader :result

      def initialize(result:)
        @result = result
      end

      def self.from_hash(data)
        new(result: VerifyResult.from_hash(data))
      end
    end

    class DailyQuota
      attr_reader :limit, :used, :remaining

      def initialize(limit: nil, used: nil, remaining: nil)
        @limit = limit
        @used = used
        @remaining = remaining
      end

      def self.from_hash(data)
        data = {} unless data.is_a?(Hash)
        new(
          limit: HashAccess.fetch(data, :limit),
          used: HashAccess.fetch(data, :used),
          remaining: HashAccess.fetch(data, :remaining)
        )
      end
    end

    class Plan
      attr_reader :name, :code, :billing_period

      def initialize(name: nil, code: nil, billing_period: nil)
        @name = name
        @code = code
        @billing_period = billing_period
      end

      def self.from_hash(data)
        data = {} unless data.is_a?(Hash)
        new(
          name: HashAccess.fetch(data, :name),
          code: HashAccess.fetch(data, :code),
          billing_period: HashAccess.fetch(data, :billing_period)
        )
      end
    end

    # Account usage from get_usage() — credits + plan + daily quota.
    class Usage
      attr_reader :credits_balance, :plan, :daily_quota

      def initialize(credits_balance: nil, plan: nil, daily_quota: nil)
        @credits_balance = credits_balance
        @plan = plan
        @daily_quota = daily_quota
      end

      def self.from_hash(data)
        data = {} unless data.is_a?(Hash)
        plan_raw = HashAccess.fetch(data, :plan)
        quota_raw = HashAccess.fetch(data, :daily_quota)
        new(
          credits_balance: HashAccess.fetch(data, :credits_balance),
          plan: plan_raw.is_a?(Hash) ? Plan.from_hash(plan_raw) : nil,
          daily_quota: quota_raw.is_a?(Hash) ? DailyQuota.from_hash(quota_raw) : nil
        )
      end
    end

    # Generic paginated list envelope.
    class Page
      attr_reader :items, :page, :per_page, :total

      def initialize(items: [], page: nil, per_page: nil, total: nil)
        @items = items
        @page = page
        @per_page = per_page
        @total = total
      end

      def self.from_hash(data, items_key: :data)
        data = {} unless data.is_a?(Hash)
        items = HashAccess.fetch(data, items_key)
        items = HashAccess.fetch(data, :items) || [] if items.nil?
        meta_raw = HashAccess.fetch(data, :meta)
        meta = meta_raw.is_a?(Hash) ? meta_raw : data
        new(
          items: Array(items),
          page: HashAccess.fetch(meta, :current_page) || HashAccess.fetch(meta, :page),
          per_page: HashAccess.fetch(meta, :per_page),
          total: HashAccess.fetch(meta, :total)
        )
      end
    end
  end
end
