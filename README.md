# screenshotcenter

Official Ruby SDK for the [ScreenshotCenter](https://screenshotcenter.com) API.

## Requirements

- Ruby ≥ 2.5

## Installation

```bash
gem install screenshotcenter
```

Or in your Gemfile:

```ruby
gem "screenshotcenter"
```

## Quick start

```ruby
require "screenshotcenter"

client = ScreenshotCenter::Client.new(ENV["SCREENSHOTCENTER_API_KEY"])

shot   = client.screenshot.create("https://example.com")
result = client.wait_for(shot["id"])
puts result["url"]     # final URL
puts result["status"]  # "finished"
```

## Use cases

### Geo-targeting

```ruby
shot = client.screenshot.create("https://example.com",
  country: "fr", lang: "fr-FR", tz: "Europe/Paris")
```

### PDF

```ruby
shot = client.screenshot.create("https://example.com", pdf: true)
done = client.wait_for(shot["id"])
client.screenshot.save_pdf(done["id"], "/tmp/page.pdf")
```

### HTML snapshot

```ruby
shot = client.screenshot.create("https://example.com", html: true)
done = client.wait_for(shot["id"])
client.screenshot.save_html(done["id"], "/tmp/page.html")
```

### Video

```ruby
shot = client.screenshot.create("https://example.com",
  video: true, video_length: 5)
done = client.wait_for(shot["id"])
client.screenshot.save_video(done["id"], "/tmp/page.webm")
```

### Multiple shots

```ruby
shot = client.screenshot.create("https://example.com", shots: 5)
done = client.wait_for(shot["id"])
client.screenshot.save_image(done["id"], "/tmp/shot3.png", shot: 3)
```

### Save all artifacts

```ruby
done  = client.wait_for(shot["id"])
files = client.screenshot.save_all(done["id"], "/tmp/screenshots")
puts files[:image]  # /tmp/screenshots/1001.png
```

### Batch

```ruby
# Requires batch worker service to be running
urls  = ["https://example.com", "https://example.org"]
batch = client.batch.create(urls, "us")
done  = client.batch.wait_for(batch["id"], interval: 3, timeout: 120)
client.batch.save_zip(done["id"], "/tmp/batch.zip")
```

### Credit balance

```ruby
info = client.account.info
puts info["balance"]
```

### Error handling

```ruby
begin
  result = client.wait_for(shot["id"], interval: 2, timeout: 60)
rescue ScreenshotCenter::ScreenshotFailedError => e
  puts "Failed: #{e.reason}"
rescue ScreenshotCenter::TimeoutError => e
  puts "Timed out after #{e.timeout_ms}ms"
rescue ScreenshotCenter::ApiError => e
  puts "API error #{e.status}: #{e.message}"
end
```

## API reference

### `ScreenshotCenter::Client.new(api_key, base_url:, timeout:, http:)`

| Parameter | Default | Description |
|-----------|---------|-------------|
| `api_key` | — | Required |
| `base_url` | production | Override API base URL |
| `timeout` | 30 | HTTP timeout in seconds |
| `http` | built-in | Injectable HTTP transport for testing |

### `client.screenshot`

| Method | Description |
|--------|-------------|
| `create(url, **params)` | Create a screenshot |
| `info(id)` | Get screenshot metadata |
| `list(**params)` | List screenshots |
| `search(url, **params)` | Search by URL |
| `thumbnail(id, **params)` | Raw image bytes |
| `html(id)` | Raw HTML bytes |
| `pdf(id)` | Raw PDF bytes |
| `video(id)` | Raw video bytes |
| `delete(id, data:)` | Delete a screenshot |
| `save_image(id, path, **params)` | Save image to disk |
| `save_html(id, path)` | Save HTML to disk |
| `save_pdf(id, path)` | Save PDF to disk |
| `save_video(id, path)` | Save video to disk |
| `save_all(id, directory, basename:)` | Save all artifacts |

### `client.batch`

| Method | Description |
|--------|-------------|
| `create(urls, country, **params)` | Create a batch |
| `info(id)` | Get batch status |
| `list(**params)` | List batches |
| `download(id)` | Download ZIP bytes |
| `save_zip(id, path)` | Save ZIP to disk |
| `wait_for(id, interval:, timeout:)` | Poll until done |

### `client.account`

| Method | Description |
|--------|-------------|
| `info` | Get account info (balance, plan) |

### `client.wait_for(id, interval: 2.0, timeout: 120.0)`

Poll a screenshot until `finished` or `error`.

## Testing

### Environment variables

| Variable | Description |
|----------|-------------|
| `SCREENSHOTCENTER_API_KEY` | Required for integration tests |
| `SCREENSHOTCENTER_BASE_URL` | Override base URL (default: production) |

### Running tests

```bash
# Unit tests only — no credentials needed
ruby spec/client_spec.rb

# Integration tests against a local instance
SCREENSHOTCENTER_API_KEY=your_key \
SCREENSHOTCENTER_BASE_URL=http://localhost:3000/api/v1 \
ruby spec/integration_spec.rb
```

## License

MIT — see [LICENSE](LICENSE).
