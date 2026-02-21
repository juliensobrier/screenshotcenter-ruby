require "minitest/autorun"
require "tempfile"
require_relative "../lib/screenshotcenter"

# Integration tests — run only when SCREENSHOTCENTER_API_KEY is set.
#
#   # Unit tests only (default):
#   ruby spec/client_spec.rb
#
#   # Unit + integration against a local instance:
#   SCREENSHOTCENTER_API_KEY=your_key \
#   SCREENSHOTCENTER_BASE_URL=http://localhost:3000/api/v1 \
#   ruby spec/integration_spec.rb

class IntegrationTest < Minitest::Test

  def setup
    skip "SCREENSHOTCENTER_API_KEY not set" unless ENV["SCREENSHOTCENTER_API_KEY"]

    opts = {}
    opts[:base_url] = ENV["SCREENSHOTCENTER_BASE_URL"] if ENV["SCREENSHOTCENTER_BASE_URL"]
    @client      = ScreenshotCenter::Client.new(ENV["SCREENSHOTCENTER_API_KEY"], **opts)
    @created_ids = []
  end

  def teardown
    return unless @client

    @created_ids.each do |id|
      @client.screenshot.delete(id) rescue nil
    end
  end

  def create_and_wait(url, **params)
    shot = @client.screenshot.create(url, **params)
    @created_ids << shot["id"]
    @client.wait_for(shot["id"], interval: 3, timeout: 110)
  end

  def test_account_info
    info = @client.account.info
    assert info.key?("balance")
  end

  def test_create_and_wait
    result = create_and_wait("https://example.com")
    assert_equal "finished", result["status"]
    refute_empty result["url"]
  end

  def test_create_with_geo_params
    result = create_and_wait("https://example.com", country: "us", lang: "en-US")
    assert_equal "finished", result["status"]
  end

  def test_info
    shot = @client.screenshot.create("https://example.com")
    @created_ids << shot["id"]
    info = @client.screenshot.info(shot["id"])
    assert_equal shot["id"], info["id"]
  end

  def test_list
    list = @client.screenshot.list(limit: 5)
    assert_kind_of Array, list
  end

  def test_search
    results = @client.screenshot.search("example.com", limit: 5)
    assert_kind_of Array, results
  end

  def test_save_image
    result = create_and_wait("https://example.com")
    tmp    = Tempfile.new(["sc_", ".png"])
    @client.screenshot.save_image(result["id"], tmp.path)
    assert tmp.size > 0
    tmp.close!
  end

  def test_invalid_api_key
    bad = ScreenshotCenter::Client.new(
      "invalid-key",
      base_url: ENV["SCREENSHOTCENTER_BASE_URL"] || ScreenshotCenter::Client::DEFAULT_BASE_URL
    )
    assert_raises(ScreenshotCenter::ApiError) { bad.account.info }
  end

  def test_batch_create_and_wait
    # Requires batch worker service to be running
    batch  = @client.batch.create(["https://example.com", "https://example.org"], "us")
    result = @client.batch.wait_for(batch["id"], interval: 3, timeout: 110)
    assert_includes %w[finished error], result["status"]
  end
end
