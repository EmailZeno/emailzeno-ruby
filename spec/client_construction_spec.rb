# frozen_string_literal: true

require "spec_helper"

RSpec.describe "EmailZeno::Client construction (CONTRACT §1)" do
  it "rejects a non-https base_url by default" do
    expect do
      EmailZeno::Client.new("ec_test_EXAMPLE", base_url: "http://app.emailzeno.com/api")
    end.to raise_error(ArgumentError, /https/)
  end

  it "allows a non-https base_url with allow_insecure: true" do
    client = EmailZeno::Client.new(
      "ec_test_EXAMPLE", base_url: "http://localhost:8080/api", allow_insecure: true
    )
    expect(client).not_to be_nil
  end

  it "rejects an empty api_key" do
    expect { EmailZeno::Client.new("") }.to raise_error(ArgumentError)
  end

  it "rejects a nil api_key" do
    expect { EmailZeno::Client.new(nil) }.to raise_error(ArgumentError)
  end

  it "accepts an https base_url by default" do
    client = EmailZeno::Client.new("ec_test_EXAMPLE")
    expect(client).not_to be_nil
  end
end
