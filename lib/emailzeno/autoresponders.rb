# frozen_string_literal: true

module EmailZeno
  # Namespace for autoresponders.* methods (permission-gated: needs
  # autoresponders.view / autoresponders.push and an OAuth-connected ESP).
  # A key lacking the permission gets HTTP 403 {code: "missing_permission"},
  # mapped to EmailZeno::PermissionError by the transport layer.
  class Autoresponders
    def initialize(http)
      @http = http
    end

    def list_connections
      Models::Page.from_hash(@http.get("/v1/autoresponders/connections"))
    end

    def list_lists(connection_id)
      Models::Page.from_hash(@http.get("/v1/autoresponders/connections/#{connection_id}/lists"))
    end

    # Push job results to a connected ESP list.
    #
    # Mutating (writes to a third-party ESP) — never auto-retried, per
    # CONTRACT §5.
    def push_job(job_id, connection_id, list_id, filters: nil, tags: nil)
      payload = { connection_id: connection_id, list_id: list_id }
      payload[:filters] = filters unless filters.nil?
      payload[:tags] = tags unless tags.nil?
      result = @http.post("/v1/autoresponders/jobs/#{job_id}/push", json: payload)
      result.is_a?(Hash) ? result : {}
    end

    def get_push(push_id)
      result = @http.get("/v1/autoresponders/pushes/#{push_id}")
      result.is_a?(Hash) ? result : {}
    end
  end
end
