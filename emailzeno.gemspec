lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)

require "emailzeno/version"

Gem::Specification.new do |spec|
  spec.name          = "emailzeno"
  spec.version       = EmailZeno::VERSION
  spec.authors       = ["EmailZeno"]
  spec.email         = ["support@emailzeno.com"]

  spec.summary       = "Official Ruby client for the EmailZeno bulk SMTP email verification API."
  spec.description   = "Official Ruby client for the EmailZeno (emailzeno.com) real-time SMTP " \
                        "email verification API: single verify, bulk verify (async job), job " \
                        "status/results, usage, and autoresponders push. Zero runtime deps " \
                        "(stdlib net/http only)."
  spec.homepage      = "https://emailzeno.com"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 2.6"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => "https://github.com/emailzeno/emailzeno-ruby",
    "changelog_uri" => "https://github.com/emailzeno/emailzeno-ruby/blob/main/CHANGELOG.md",
    "rubygems_mfa_required" => "true",
  }

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["lib/**/*.rb"] + %w[README.md LICENSE CHANGELOG.md emailzeno.gemspec]
  end
  spec.require_paths = ["lib"]

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.12"
  spec.add_development_dependency "webmock", "~> 3.19"
end
