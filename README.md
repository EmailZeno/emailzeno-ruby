# EmailZeno Ruby SDK

Official Ruby client for the [EmailZeno](https://emailzeno.com) real-time SMTP email verification API.
Every probe uses `EHLO → MAIL FROM → RCPT TO → QUIT` — no `DATA` is ever sent, so your sender reputation stays clean.

![Gem](https://img.shields.io/gem/v/emailzeno) ![License](https://img.shields.io/badge/license-MIT-blue)

Zero runtime dependencies — built on Ruby's stdlib `net/http`. Requires Ruby >= 2.6.

## Install

```
gem install emailzeno
```

Or add to your `Gemfile`:

```ruby
gem "emailzeno"
```

## Quickstart

```ruby
require "emailzeno"

client = EmailZeno::Client.new("ec_live_xxx")

result = client.verify("someone@example.com")
puts "#{result.status} #{result.state} #{result.quality_score}"
```

`result` exposes both EmailZeno fields (`status`, `quality_score`, `signals`, …) and Emailable-compatible
aliases (`state`, `reason`, `score`, …). Use `result.deliverable?` for a quick boolean.

## Bulk verification

Bulk is asynchronous: submit returns a **job handle** (not results). Poll for results.

```ruby
require "emailzeno"

client = EmailZeno::Client.new("ec_live_xxx")

job = client.verify_bulk(["a@example.com", "b@example.com"]) # Array, or a CSV string

# Poll until the job reaches a terminal state (raises on failed/cancelled, bounded by timeout).
status = client.wait_for_job(job.job_id, poll_interval: 2.0, timeout: 300)

page = client.get_job_results(job.job_id, page: 1, per_page: 50)
page.items.each { |row| puts row }

# Or fetch the full result set as CSV:
csv_text = client.export_job_results(job.job_id)
```

> A test-mode (`ec_test_`) key returns results inline in the `verify_bulk` response (`job.results`,
> `job.test_mode == true`) instead of a job handle — check `job.test_mode` before polling.

## Error handling

```ruby
require "emailzeno"

client = EmailZeno::Client.new("ec_live_xxx")

begin
  result = client.verify("someone@example.com")
rescue EmailZeno::InsufficientCreditsError => e
  puts "Need #{e.required} credits, have #{e.balance}"
rescue EmailZeno::RateLimitError => e
  puts "Rate limited, retry after #{e.retry_after}s"
rescue EmailZeno::ValidationError => e
  puts e.errors
rescue EmailZeno::Error => e
  puts "Verification failed: #{e.message}"
end
```

Exceptions: `AuthenticationError` (401), `InsufficientCreditsError` (402), `PermissionError` (403),
`ValidationError` (422), `RateLimitError` (429, exposes `retry_after`), `ServiceUnavailableError` (503/504),
`TimeoutError`, `ConnectionError` — all extend `EmailZeno::Error`.

> **Retry note:** the SDK auto-retries only idempotent GETs. `verify` / `verify_bulk` / autoresponder pushes
> are never auto-retried (they charge credits / write to third parties) — handle their failures yourself.

## Autoresponders

Permission-gated (`autoresponders.view` / `autoresponders.push`); needs an OAuth-connected ESP.

```ruby
connections = client.autoresponders.list_connections
lists = client.autoresponders.list_lists(connections.items.first[:id])
push = client.autoresponders.push_job(job.job_id, connections.items.first[:id], lists.items.first[:id])
client.autoresponders.get_push(push[:id])
```

`Page#items`, `ping`, `push_job`, and `get_push` return plain Hashes with **symbol** keys (the SDK parses
JSON with `symbolize_names: true`) — use `row[:status]`, not `row["status"]`.

## Migrating from Emailable

Change the base URL to `https://app.emailzeno.com/api` and use an `ec_live_` key. The response includes
Emailable-style `state` / `reason` / `score` fields, so most code needs no other change.

## Get an API key

Sign up at [emailzeno.com](https://emailzeno.com) → **API & Usage**. Keys are prefixed `ec_live_`
(production) or `ec_test_` (test mode — synthetic results, no credits used).

## Development

```
bundle install
bundle exec rspec
```

## Links

- API docs: https://emailzeno.com/docs
- All SDKs: https://emailzeno.com/docs/sdks
- OpenAPI spec: https://emailzeno.com/openapi.yaml

## License

MIT — see [LICENSE](./LICENSE).
