# frozen_string_literal: true

require "spec_helper"

RSpec.describe "GET-only retry policy (CONTRACT §5)" do
  it "retries a GET on 503 then succeeds" do
    stub_request(:get, "#{BASE_URL}/v1/ping").to_return(
      { status: 503, body: { message: "unavailable" }.to_json },
      { status: 503, body: { message: "unavailable" }.to_json },
      { status: 200, headers: { "Content-Type" => "application/json" },
        body: { ok: true, credits_balance: 100 }.to_json }
    )

    client = EmailZeno::Client.new(FAKE_API_KEY, base_url: BASE_URL, max_retries: 3)
    result = client.ping

    expect(result[:ok]).to be(true)
    expect(a_request(:get, "#{BASE_URL}/v1/ping")).to have_been_made.times(3)
  end

  it "exhausts retries and raises" do
    stub_request(:get, "#{BASE_URL}/v1/ping").to_return(status: 503, body: { message: "unavailable" }.to_json)

    client = EmailZeno::Client.new(FAKE_API_KEY, base_url: BASE_URL, max_retries: 2)
    expect { client.ping }.to raise_error(EmailZeno::ServiceUnavailableError)

    expect(a_request(:get, "#{BASE_URL}/v1/ping")).to have_been_made.times(3) # initial + 2 retries
  end

  it "does not retry other 4xx statuses" do
    stub_request(:get, "#{BASE_URL}/v1/jobs/999").to_return(status: 404, body: { message: "not found" }.to_json)

    client = EmailZeno::Client.new(FAKE_API_KEY, base_url: BASE_URL, max_retries: 3)
    expect { client.get_job(999) }.to raise_error(EmailZeno::Error)

    expect(a_request(:get, "#{BASE_URL}/v1/jobs/999")).to have_been_made.times(1)
  end

  it "retries on 429 honoring Retry-After" do
    stub_request(:get, "#{BASE_URL}/v1/ping").to_return(
      { status: 429, headers: { "Retry-After" => "0" }, body: { message: "slow down" }.to_json },
      { status: 200, headers: { "Content-Type" => "application/json" }, body: { ok: true }.to_json }
    )

    client = EmailZeno::Client.new(FAKE_API_KEY, base_url: BASE_URL, max_retries: 2)
    result = client.ping

    expect(result[:ok]).to be(true)
    expect(a_request(:get, "#{BASE_URL}/v1/ping")).to have_been_made.times(2)
  end
end
