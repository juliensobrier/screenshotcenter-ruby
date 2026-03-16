require "minitest/autorun"
require "json"
require_relative "../lib/screenshotcenter"

class ClientTest < Minitest::Test

  # ── Fixtures ─────────────────────────────────────────────────────────────────

  SHOT = {
    "id" => 1001, "status" => "finished", "url" => "https://example.com",
    "final_url" => "https://example.com/", "error" => nil, "cost" => 1,
    "country" => "us", "has_html" => false, "has_pdf" => false,
    "has_video" => false, "shots" => 1
  }.freeze

  BATCH   = { "id" => 2001, "status" => "finished", "count" => 3 }.freeze
  ACCOUNT = { "balance" => 500, "plan" => "pro" }.freeze

  def json_ok(data)
    { status: 200, body: JSON.generate({ "success" => true, "data" => data }), content_type: "application/json" }
  end

  def json_error(message, status)
    { status: status, body: JSON.generate({ "success" => false, "error" => message }), content_type: "application/json" }
  end

  def binary_ok(content)
    { status: 200, body: content, content_type: "image/png" }
  end

  def make_client(responses)
    queue = responses.dup
    http  = ->(_method, _url, _body, _ct) { queue.shift }
    ScreenshotCenter::Client.new("test-key", http: http)
  end

  def capture_client(responses)
    calls = []
    queue = responses.dup
    http  = lambda do |method, url, body, ct|
      calls << { method: method, url: url, body: body, content_type: ct }
      queue.shift
    end
    [ScreenshotCenter::Client.new("test-key", http: http), calls]
  end

  # ── Constructor ───────────────────────────────────────────────────────────────

  def test_raises_on_empty_api_key
    assert_raises(ArgumentError) { ScreenshotCenter::Client.new("") }
  end

  def test_raises_on_nil_api_key
    assert_raises(ArgumentError) { ScreenshotCenter::Client.new(nil) }
  end

  def test_default_base_url
    c = ScreenshotCenter::Client.new("key")
    assert_match(/api\.screenshotcenter\.com/, c.instance_variable_get(:@base_url))
  end

  def test_custom_base_url
    c = ScreenshotCenter::Client.new("key", base_url: "http://localhost:3000/api/v1")
    assert_match(/localhost/, c.instance_variable_get(:@base_url))
  end

  def test_trailing_slash_stripped
    c = ScreenshotCenter::Client.new("key", base_url: "http://example.com/api/v1/")
    refute(c.instance_variable_get(:@base_url).end_with?("/"))
  end

  def test_namespaces_attached
    c = ScreenshotCenter::Client.new("key")
    assert_instance_of(ScreenshotCenter::ScreenshotNamespace, c.screenshot)
    assert_instance_of(ScreenshotCenter::BatchNamespace, c.batch)
    assert_instance_of(ScreenshotCenter::AccountNamespace, c.account)
    assert_instance_of(ScreenshotCenter::CrawlNamespace, c.crawl)
  end

  # ── screenshot.create ─────────────────────────────────────────────────────────

  def test_create_returns_screenshot
    c      = make_client([json_ok(SHOT)])
    result = c.screenshot.create("https://example.com")
    assert_equal 1001, result["id"]
    assert_equal "finished", result["status"]
  end

  def test_create_sends_url_and_key
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.create("https://example.com")
    assert_includes calls[0][:url], "url="
    assert_includes calls[0][:url], "key=test-key"
  end

  def test_create_passes_optional_params
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.create("https://example.com", country: "fr", shots: 3)
    assert_includes calls[0][:url], "country=fr"
    assert_includes calls[0][:url], "shots=3"
  end

  def test_create_passes_unknown_future_params
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.create("https://example.com", future_param: "xyz")
    assert_includes calls[0][:url], "future_param=xyz"
  end

  def test_create_raises_on_empty_url
    c = ScreenshotCenter::Client.new("key")
    assert_raises(ArgumentError) { c.screenshot.create("") }
  end

  def test_create_raises_api_error_on_401
    c   = make_client([json_error("Unauthorized", 401)])
    err = assert_raises(ScreenshotCenter::ApiError) { c.screenshot.create("https://example.com") }
    assert_equal 401, err.status
  end

  def test_create_api_error_has_code
    resp = { status: 422, body: '{"success":false,"error":"Validation failed","code":"INVALID_PARAMS"}', content_type: "application/json" }
    c    = make_client([resp])
    err  = assert_raises(ScreenshotCenter::ApiError) { c.screenshot.create("bad-url") }
    assert_equal "INVALID_PARAMS", err.code
  end

  # ── screenshot.info ───────────────────────────────────────────────────────────

  def test_info_returns_screenshot
    c      = make_client([json_ok(SHOT)])
    result = c.screenshot.info(1001)
    assert_equal 1001, result["id"]
  end

  def test_info_sends_id_param
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.info(1001)
    assert_includes calls[0][:url], "id=1001"
  end

  def test_info_raises_on_404
    c   = make_client([json_error("Not found", 404)])
    err = assert_raises(ScreenshotCenter::ApiError) { c.screenshot.info(999) }
    assert_equal 404, err.status
  end

  # ── screenshot.list ───────────────────────────────────────────────────────────

  def test_list_returns_array
    c      = make_client([json_ok([SHOT])])
    result = c.screenshot.list
    assert_kind_of Array, result
    assert_equal 1, result.length
  end

  def test_list_passes_params
    c, calls = capture_client([json_ok([])])
    c.screenshot.list(limit: 5, offset: 10)
    assert_includes calls[0][:url], "limit=5"
    assert_includes calls[0][:url], "offset=10"
  end

  # ── screenshot.search ─────────────────────────────────────────────────────────

  def test_search_returns_array
    c      = make_client([json_ok([SHOT])])
    result = c.screenshot.search("example.com")
    assert_kind_of Array, result
  end

  def test_search_sends_url_param
    c, calls = capture_client([json_ok([])])
    c.screenshot.search("example.com")
    assert_includes calls[0][:url], "url=example.com"
  end

  def test_search_raises_on_empty_url
    c = ScreenshotCenter::Client.new("key")
    assert_raises(ArgumentError) { c.screenshot.search("") }
  end

  # ── screenshot.thumbnail ──────────────────────────────────────────────────────

  def test_thumbnail_returns_bytes
    c      = make_client([binary_ok("PNG-DATA")])
    result = c.screenshot.thumbnail(1001)
    assert_equal "PNG-DATA", result
  end

  def test_thumbnail_passes_options
    c, calls = capture_client([binary_ok("x")])
    c.screenshot.thumbnail(1001, width: 400, shot: 2)
    assert_includes calls[0][:url], "width=400"
    assert_includes calls[0][:url], "shot=2"
  end

  # ── save helpers ─────────────────────────────────────────────────────────────

  def test_save_image_writes_file
    tmp = Tempfile.new(["sc_", ".png"])
    c   = make_client([binary_ok("PNG-CONTENT")])
    c.screenshot.save_image(1001, tmp.path)
    assert_equal "PNG-CONTENT", File.binread(tmp.path)
    tmp.close!
  end

  def test_save_image_creates_directories
    dir  = File.join(Dir.tmpdir, "sc_test_#{rand(10_000)}")
    path = File.join(dir, "a", "b", "shot.png")
    c    = make_client([binary_ok("PNG")])
    c.screenshot.save_image(1001, path)
    assert File.exist?(path)
    FileUtils.rm_rf(dir)
  end

  def test_save_pdf_writes_file
    tmp = Tempfile.new(["sc_", ".pdf"])
    c   = make_client([binary_ok("%PDF-1.4")])
    c.screenshot.save_pdf(1001, tmp.path)
    assert_equal "%PDF-1.4", File.binread(tmp.path)
    tmp.close!
  end

  def test_save_html_writes_file
    tmp = Tempfile.new(["sc_", ".html"])
    c   = make_client([binary_ok("<html></html>")])
    c.screenshot.save_html(1001, tmp.path)
    assert_equal "<html></html>", File.binread(tmp.path)
    tmp.close!
  end

  # ── wait_for ─────────────────────────────────────────────────────────────────

  def test_wait_for_resolves_when_finished
    c      = make_client([json_ok(SHOT)])
    result = c.wait_for(1001)
    assert_equal "finished", result["status"]
  end

  def test_wait_for_polls_until_finished
    proc_shot = SHOT.merge("status" => "processing")
    c         = make_client([json_ok(proc_shot), json_ok(proc_shot), json_ok(SHOT)])
    result    = c.wait_for(1001, interval: 0.001)
    assert_equal "finished", result["status"]
  end

  def test_wait_for_raises_screenshot_failed_error
    err_shot = SHOT.merge("status" => "error", "error" => "DNS failure")
    c        = make_client([json_ok(err_shot)])
    err      = assert_raises(ScreenshotCenter::ScreenshotFailedError) { c.wait_for(1001) }
    assert_equal 1001, err.screenshot_id
    assert_equal "DNS failure", err.reason
  end

  def test_wait_for_raises_timeout_error
    proc_shot = SHOT.merge("status" => "processing")
    c         = make_client(Array.new(10, json_ok(proc_shot)))
    assert_raises(ScreenshotCenter::TimeoutError) { c.wait_for(1001, interval: 0.001, timeout: 0.001) }
  end

  # ── steps / trackers serialization ───────────────────────────────────────

  def test_steps_serialized_as_json
    steps = [{ "command" => "click", "element" => "#accept" }, { "command" => "sleep", "value" => 2 }]
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.create("https://example.com", steps: steps)
    url = calls[0][:url]
    assert_includes url, "steps="
    uri = URI.parse(url)
    params = URI.decode_www_form(uri.query).to_h
    decoded = JSON.parse(params["steps"])
    assert_equal steps, decoded
  end

  def test_trackers_serialized_as_json
    trackers = [{ "id" => "ga", "name" => "GA", "value" => "UA-12345" }]
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.create("https://example.com", trackers: trackers)
    url = calls[0][:url]
    uri = URI.parse(url)
    params = URI.decode_www_form(uri.query).to_h
    decoded = JSON.parse(params["trackers"])
    assert_equal trackers, decoded
  end

  def test_primitive_array_expanded_as_repeated_keys
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.create("https://example.com", tag: ["homepage", "prod"])
    url = calls[0][:url]
    uri = URI.parse(url)
    tags = URI.decode_www_form(uri.query).select { |k, _| k == "tag" }.map(&:last)
    assert_equal ["homepage", "prod"], tags
  end

  def test_steps_not_stringified_as_ruby_inspect
    steps = [{ "command" => "click", "element" => "button" }]
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.create("https://example.com", steps: steps)
    url = calls[0][:url]
    refute_includes url, "%3D%3E"
    refute_includes url, "=>"
  end

  def test_hash_param_serialized_as_json
    geo = { "lat" => 48.8566, "lon" => 2.3522 }
    c, calls = capture_client([json_ok(SHOT)])
    c.screenshot.create("https://example.com", geo_overrides: geo)
    url = calls[0][:url]
    uri = URI.parse(url)
    params = URI.decode_www_form(uri.query).to_h
    decoded = JSON.parse(params["geo_overrides"])
    assert_equal geo, decoded
  end

  # ── batch.create ─────────────────────────────────────────────────────────────

  def test_batch_create_from_array
    c      = make_client([json_ok(BATCH)])
    result = c.batch.create(["https://example.com", "https://example.org"], "us")
    assert_equal 2001, result["id"]
  end

  def test_batch_create_from_string
    c      = make_client([json_ok(BATCH)])
    result = c.batch.create("https://example.com\nhttps://example.org", "us")
    assert_equal 2001, result["id"]
  end

  def test_batch_create_uses_post_method
    c, calls = capture_client([json_ok(BATCH)])
    c.batch.create(["https://example.com"], "us")
    assert_equal "POST", calls[0][:method]
  end

  def test_batch_create_raises_on_empty_country
    c = ScreenshotCenter::Client.new("key")
    assert_raises(ArgumentError) { c.batch.create(["https://example.com"], "") }
  end

  # ── batch.wait_for ────────────────────────────────────────────────────────────

  def test_batch_wait_for_resolves_on_finished
    c      = make_client([json_ok(BATCH)])
    result = c.batch.wait_for(2001)
    assert_equal "finished", result["status"]
  end

  def test_batch_wait_for_resolves_on_error
    err_batch = BATCH.merge("status" => "error")
    c         = make_client([json_ok(err_batch)])
    result    = c.batch.wait_for(2001)
    assert_equal "error", result["status"]
  end

  def test_batch_wait_for_raises_timeout
    proc_batch = BATCH.merge("status" => "processing")
    c          = make_client(Array.new(10, json_ok(proc_batch)))
    assert_raises(ScreenshotCenter::TimeoutError) { c.batch.wait_for(2001, interval: 0.001, timeout: 0.001) }
  end

  # ── account.info ─────────────────────────────────────────────────────────────

  def test_account_info_returns_balance
    c      = make_client([json_ok(ACCOUNT)])
    result = c.account.info
    assert_equal 500, result["balance"]
  end

  def test_account_info_sends_key
    c, calls = capture_client([json_ok(ACCOUNT)])
    c.account.info
    assert_includes calls[0][:url], "key=test-key"
  end

  # ── Error classes ─────────────────────────────────────────────────────────────

  def test_api_error_properties
    e = ScreenshotCenter::ApiError.new("Bad request", status: 400, code: "INVALID_PARAMS")
    assert_equal 400, e.status
    assert_equal "INVALID_PARAMS", e.code
    assert_equal "Bad request", e.message
  end

  def test_timeout_error_properties
    e = ScreenshotCenter::TimeoutError.new(1001, 30_000)
    assert_equal 1001, e.screenshot_id
    assert_equal 30_000, e.timeout_ms
    assert_includes e.message, "1001"
  end

  def test_screenshot_failed_error_properties
    e = ScreenshotCenter::ScreenshotFailedError.new(1001, "DNS failure")
    assert_equal 1001, e.screenshot_id
    assert_equal "DNS failure", e.reason
    assert_includes e.message, "DNS failure"
  end

  require "tempfile"
end
