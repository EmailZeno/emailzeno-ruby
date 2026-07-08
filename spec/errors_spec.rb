# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Error taxonomy (CONTRACT §4)" do
  let(:client) { build_client }

  it "maps 401 to AuthenticationError" do
    stub_request(:post, "#{BASE_URL}/v1/verify")
      .to_return(status: 401, body: { message: "Invalid API key" }.to_json)

    expect { client.verify("someone@example.com") }.to raise_error(EmailZeno::AuthenticationError) do |e|
      expect(e.status).to eq(401)
    end
  end

  it "maps 402 to InsufficientCreditsError with required/balance" do
    stub_request(:post, "#{BASE_URL}/v1/verify")
      .to_return(status: 402, body: { message: "Not enough credits", required: 1, balance: 0 }.to_json)

    expect { client.verify("someone@example.com") }.to raise_error(EmailZeno::InsufficientCreditsError) do |e|
      expect(e.required).to eq(1)
      expect(e.balance).to eq(0)
    end
  end

  it "maps 403 to PermissionError with code" do
    stub_request(:get, "#{BASE_URL}/v1/autoresponders/connections")
      .to_return(status: 403, body: { message: "Missing permission", code: "missing_permission" }.to_json)

    expect { client.autoresponders.list_connections }.to raise_error(EmailZeno::PermissionError) do |e|
      expect(e.code).to eq("missing_permission")
    end
  end

  it "maps 422 to ValidationError with errors hash" do
    stub_request(:post, "#{BASE_URL}/v1/verify").to_return(
      status: 422,
      body: {
        message: "The email field is invalid.",
        errors: { email: ["The email field is invalid."] }
      }.to_json
    )

    expect { client.verify("someone@example.com") }.to raise_error(EmailZeno::ValidationError) do |e|
      expect(e.errors[:email]).to eq(["The email field is invalid."])
    end
  end

  it "maps 429 to RateLimitError honoring Retry-After (verify is POST, never retried)" do
    stub_request(:post, "#{BASE_URL}/v1/verify")
      .to_return(status: 429, headers: { "Retry-After" => "12" }, body: { message: "Too many requests" }.to_json)

    expect { client.verify("someone@example.com") }.to raise_error(EmailZeno::RateLimitError) do |e|
      expect(e.retry_after).to eq(12.0)
    end
  end

  it "maps 503 to ServiceUnavailableError" do
    stub_request(:post, "#{BASE_URL}/v1/verify")
      .to_return(status: 503, body: { message: "Engine unavailable" }.to_json)

    expect { client.verify("someone@example.com") }.to raise_error(EmailZeno::ServiceUnavailableError)
  end

  it "maps 504 to ServiceUnavailableError" do
    stub_request(:post, "#{BASE_URL}/v1/verify")
      .to_return(status: 504, body: { message: "Upstream timeout" }.to_json)

    expect { client.verify("someone@example.com") }.to raise_error(EmailZeno::ServiceUnavailableError)
  end
end
