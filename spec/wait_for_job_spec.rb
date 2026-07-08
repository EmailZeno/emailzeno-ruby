# frozen_string_literal: true

require "spec_helper"

RSpec.describe "EmailZeno::Client#wait_for_job (CONTRACT §6)" do
  let(:client) { build_client }

  def job_response(status)
    { status: 200, headers: { "Content-Type" => "application/json" },
      body: { job: { id: 1, status: status, total_emails: 10 } }.to_json }
  end

  it "returns once the job reaches completed" do
    call_count = 0
    stub_request(:get, "#{BASE_URL}/v1/jobs/1").to_return do
      call_count += 1
      job_response(call_count < 3 ? "processing" : "completed")
    end

    result = client.wait_for_job(1, poll_interval: 0.01, timeout: 5)

    expect(result.status).to eq("completed")
    expect(call_count).to eq(3)
  end

  it "raises when the job ends up failed" do
    stub_request(:get, "#{BASE_URL}/v1/jobs/1").to_return(job_response("failed"))

    expect { client.wait_for_job(1, poll_interval: 0.01, timeout: 5) }
      .to raise_error(EmailZeno::Error, /failed/)
  end

  it "raises when the job ends up cancelled" do
    stub_request(:get, "#{BASE_URL}/v1/jobs/1").to_return(job_response("cancelled"))

    expect { client.wait_for_job(1, poll_interval: 0.01, timeout: 5) }
      .to raise_error(EmailZeno::Error, /cancelled/)
  end

  it "raises once the timeout elapses instead of hanging forever" do
    stub_request(:get, "#{BASE_URL}/v1/jobs/1").to_return(job_response("processing"))

    fake_time = 0.0
    allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC) { fake_time }
    allow_any_instance_of(Object).to receive(:sleep) { |_, seconds| fake_time += seconds }

    expect { client.wait_for_job(1, poll_interval: 1, timeout: 3) }
      .to raise_error(EmailZeno::Error, /Timed out/)
  end

  it "rejects a non-positive poll_interval" do
    expect { client.wait_for_job(1, poll_interval: 0, timeout: 5) }.to raise_error(ArgumentError)
  end

  it "rejects a non-positive timeout" do
    expect { client.wait_for_job(1, poll_interval: 1, timeout: 0) }.to raise_error(ArgumentError)
  end
end
