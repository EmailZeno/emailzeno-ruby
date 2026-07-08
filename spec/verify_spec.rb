# frozen_string_literal: true

require "spec_helper"

RSpec.describe "EmailZeno::Client#verify and #verify_bulk" do
  let(:client) { build_client }

  it "returns a fully-populated VerifyResult on the happy path" do
    stub_request(:post, "#{BASE_URL}/v1/verify").to_return(
      status: 200,
      headers: { "Content-Type" => "application/json" },
      body: {
        email: "someone@example.com",
        status: "valid",
        flags: [],
        smtp_code: 250,
        smtp_message: "OK",
        mx_host: "mx.example.com",
        duration_ms: 120,
        quality_score: 92,
        quality_band: "excellent",
        mx_provider: "google",
        is_free_mailbox: false,
        signals: [{ key: "syntax", label: "Syntax OK", kind: "ok" }],
        credit_charged: 1,
        credit_skip_reason: nil,
        state: "deliverable",
        reason: "accepted_email",
        score: 92
      }.to_json
    )

    result = client.verify("someone@example.com")

    expect(result.email).to eq("someone@example.com")
    expect(result.status).to eq("valid")
    expect(result.state).to eq("deliverable")
    expect(result.deliverable?).to be(true)
    expect(result.valid?).to be(true)
    expect(result.signals.first.key).to eq("syntax")
  end

  it "tolerates the reduced test-mode field set (CONTRACT §11)" do
    stub_request(:post, "#{BASE_URL}/v1/verify").to_return(
      status: 200,
      headers: { "Content-Type" => "application/json" },
      body: {
        email: "someone@example.com",
        status: "valid",
        flags: [],
        smtp_code: 250,
        smtp_message: "OK",
        mx_host: "mx.example.com",
        duration_ms: 5,
        test_mode: true,
        credit_charged: 0,
        credit_skip_reason: "test_mode"
      }.to_json
    )

    result = client.verify("someone@example.com")

    expect(result.test_mode).to be(true)
    expect(result.status).to eq("valid")
    expect(result.quality_score).to be_nil
    expect(result.quality_band).to be_nil
    expect(result.mx_provider).to be_nil
    expect(result.is_free_mailbox).to be_nil
    expect(result.signals).to eq([])
    expect(result.state).to be_nil
  end

  it "rejects an empty email" do
    expect { client.verify("") }.to raise_error(ArgumentError)
  end

  it "never retries verify() on 503 (CONTRACT §5)" do
    stub = stub_request(:post, "#{BASE_URL}/v1/verify")
           .to_return(status: 503, body: { message: "engine unavailable" }.to_json)

    client_with_retries = EmailZeno::Client.new(FAKE_API_KEY, base_url: BASE_URL, max_retries: 3)
    expect { client_with_retries.verify("someone@example.com") }
      .to raise_error(EmailZeno::ServiceUnavailableError)

    expect(stub).to have_been_requested.times(1)
  end

  it "never retries verify() on transport timeout" do
    stub = stub_request(:post, "#{BASE_URL}/v1/verify").to_timeout

    client_with_retries = EmailZeno::Client.new(FAKE_API_KEY, base_url: BASE_URL, max_retries: 3)
    expect { client_with_retries.verify("someone@example.com") }.to raise_error(EmailZeno::Error)

    expect(stub).to have_been_requested.times(1)
  end

  it "never retries verify_bulk() on 503 (CONTRACT §5)" do
    stub = stub_request(:post, "#{BASE_URL}/v1/verify/bulk")
           .to_return(status: 503, body: { message: "engine unavailable" }.to_json)

    client_with_retries = EmailZeno::Client.new(FAKE_API_KEY, base_url: BASE_URL, max_retries: 3)
    expect { client_with_retries.verify_bulk(%w[a@example.com b@example.com]) }
      .to raise_error(EmailZeno::ServiceUnavailableError)

    expect(stub).to have_been_requested.times(1)
  end

  it "returns a live-mode job handle on HTTP 202" do
    stub_request(:post, "#{BASE_URL}/v1/verify/bulk").to_return(
      status: 202,
      headers: { "Content-Type" => "application/json" },
      body: {
        job_id: 42, id: "42", email_count: 2, status: "queued",
        message: "Job queued", credits_used: 2
      }.to_json
    )

    job = client.verify_bulk(%w[a@example.com b@example.com])

    expect(job.job_id).to eq(42)
    expect(job.status).to eq("queued")
    expect(job.results).to eq([])
    expect(job.test_mode).to be_nil
  end

  it "inlines results in test mode with no job_id (CONTRACT §11)" do
    stub_request(:post, "#{BASE_URL}/v1/verify/bulk").to_return(
      status: 200,
      headers: { "Content-Type" => "application/json" },
      body: {
        status: "completed",
        email_count: 1,
        results: [{ email: "a@example.com", status: "valid", flags: [], test_mode: true }],
        test_mode: true
      }.to_json
    )

    job = client.verify_bulk(["a@example.com"])

    expect(job.job_id).to be_nil
    expect(job.test_mode).to be(true)
    expect(job.results.length).to eq(1)
    expect(job.results.first.email).to eq("a@example.com")
  end

  it "splits a CSV string into an array before sending (SDK-side only)" do
    stub = stub_request(:post, "#{BASE_URL}/v1/verify/bulk")
           .with(body: hash_including("emails" => %w[a@example.com b@example.com c@example.com]))
           .to_return(
             status: 202,
             headers: { "Content-Type" => "application/json" },
             body: { job_id: 1, email_count: 3, status: "queued", credits_used: 3 }.to_json
           )

    client.verify_bulk("a@example.com, b@example.com,\nc@example.com")

    expect(stub).to have_been_requested
  end

  it "rejects an empty emails array" do
    expect { client.verify_bulk([]) }.to raise_error(ArgumentError)
  end

  it "rejects more than 100,000 emails" do
    emails = Array.new(100_001) { |i| "user#{i}@example.com" }
    expect { client.verify_bulk(emails) }.to raise_error(ArgumentError)
  end
end
