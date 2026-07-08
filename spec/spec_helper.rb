# frozen_string_literal: true

require "emailzeno"
require "webmock/rspec"

WebMock.disable_net_connect!(allow_localhost: false)

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.filter_run_when_matching :focus
  config.example_status_persistence_file_path = ".rspec_status"
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed

  # Skip real backoff/poll delays so retry and wait_for_job tests run fast.
  config.before do
    allow_any_instance_of(Object).to receive(:sleep).and_return(0)
  end
end

FAKE_API_KEY = "ec_test_EXAMPLE"
BASE_URL = "https://app.emailzeno.com/api"

def build_client(**overrides)
  EmailZeno::Client.new(FAKE_API_KEY, base_url: BASE_URL, max_retries: 2, **overrides)
end
