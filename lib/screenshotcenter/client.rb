require "net/http"
require "uri"
require "json"
require "fileutils"
require_relative "errors"

module ScreenshotCenter
  # ScreenshotCenter API client.
  #
  # @example
  #   client = ScreenshotCenter::Client.new(ENV["SCREENSHOTCENTER_API_KEY"])
  #   shot   = client.screenshot.create("https://example.com")
  #   result = client.wait_for(shot["id"])
  #   puts result["url"]
  class Client
    DEFAULT_BASE_URL = "https://api.screenshotcenter.com/api/v1"

    attr_reader :screenshot, :batch, :account, :crawl

    # @param api_key  [String]   Your ScreenshotCenter API key (required).
    # @param base_url [String]   Override the base URL (optional).
    # @param timeout  [Integer]  HTTP read/open timeout in seconds (default 30).
    # @param http     [#call]    Injectable HTTP transport for testing.
    #                            Signature: http.call(method, uri, body, content_type) -> { status:, body:, content_type: }
    def initialize(api_key, base_url: DEFAULT_BASE_URL, timeout: 30, http: nil)
      raise ArgumentError, "api_key is required" if api_key.nil? || api_key.empty?

      @api_key  = api_key
      @base_url = base_url.chomp("/")
      @timeout  = timeout
      @http     = http || method(:default_http)

      @screenshot = ScreenshotNamespace.new(self)
      @batch      = BatchNamespace.new(self)
      @account    = AccountNamespace.new(self)
      @crawl      = CrawlNamespace.new(self)
    end

    # Poll a screenshot until it reaches +finished+ or +error+.
    # @param interval [Float] seconds between polls (default 2)
    # @param timeout  [Float] total seconds to wait (default 120)
    def wait_for(id, interval: 2.0, timeout: 120.0)
      deadline = Time.now + timeout
      loop do
        s = screenshot.info(id)
        return s if s["status"] == "finished"
        raise ScreenshotFailedError.new(id, s["error"]) if s["status"] == "error"
        raise TimeoutError.new(id, (timeout * 1000).to_i) if Time.now + interval > deadline

        sleep interval
      end
    end

    # ── Internal helpers (used by namespaces) ─────────────────────────────────

    # @!visibility private
    def _get(endpoint, params = {})
      resp = @http.call("GET", build_url(endpoint, params), nil, nil)
      parse_response(resp)
    end

    # @!visibility private
    def _get_bytes(endpoint, params = {})
      resp = @http.call("GET", build_url(endpoint, params), nil, nil)
      raise_if_error(resp)
      resp[:body]
    end

    # @!visibility private
    def _post(endpoint, body, content_type, params = {})
      resp = @http.call("POST", build_url(endpoint, params), body, content_type)
      parse_response(resp)
    end

    private

    def build_url(endpoint, params)
      merged = { key: @api_key }.merge(params)
      parts = []
      merged.each do |k, v|
        next if v.nil?
        if v.is_a?(Array)
          if v.any? { |item| item.is_a?(Hash) }
            parts << [k.to_s, JSON.generate(v)]
          else
            v.each { |item| parts << [k.to_s, item.to_s] }
          end
        elsif v.is_a?(Hash)
          parts << [k.to_s, JSON.generate(v)]
        else
          parts << [k.to_s, v.to_s]
        end
      end
      query = URI.encode_www_form(parts)
      "#{@base_url}#{endpoint}?#{query}"
    end

    def parse_response(resp)
      raise_if_error(resp)
      data = JSON.parse(resp[:body])
      if data.key?("success")
        raise ApiError.new(data["error"] || "API error", status: resp[:status], code: data["code"], fields: data["fields"]) unless data["success"]
        return data["data"]
      end
      data
    rescue JSON::ParserError
      raise Error, "Invalid JSON response"
    end

    def raise_if_error(resp)
      return if resp[:status] >= 200 && resp[:status] < 300

      data = JSON.parse(resp[:body]) rescue {}
      raise ApiError.new(
        data["error"] || "HTTP #{resp[:status]}",
        status: resp[:status],
        code:   data["code"],
        fields: data["fields"]
      )
    end

    def default_http(method, url, body, content_type)
      uri  = URI.parse(url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl      = uri.scheme == "https"
      http.open_timeout = @timeout
      http.read_timeout = @timeout

      request = case method
                when "GET"  then Net::HTTP::Get.new(uri.request_uri)
                when "POST" then Net::HTTP::Post.new(uri.request_uri)
                end
      if body
        request.body = body
        request["Content-Type"] = content_type if content_type
      end

      response = http.request(request)
      { status: response.code.to_i, body: response.body.to_s, content_type: response["Content-Type"].to_s }
    end
  end

  # ── Namespaces ───────────────────────────────────────────────────────────────

  class ScreenshotNamespace
    def initialize(client)
      @client = client
    end

    def create(url, **params)
      raise ArgumentError, '"url" is required' if url.nil? || url.empty?

      @client._get("/screenshot/create", { url: url }.merge(params))
    end

    def info(id)
      @client._get("/screenshot/info", { id: id })
    end

    def list(**params)
      @client._get("/screenshot/list", params)
    end

    def search(url, **params)
      raise ArgumentError, '"url" is required' if url.nil? || url.empty?

      @client._get("/screenshot/search", { url: url }.merge(params))
    end

    def thumbnail(id, **params)
      @client._get_bytes("/screenshot/thumbnail", { id: id }.merge(params))
    end

    def html(id)
      @client._get_bytes("/screenshot/html", { id: id })
    end

    def pdf(id)
      @client._get_bytes("/screenshot/pdf", { id: id })
    end

    def video(id)
      @client._get_bytes("/screenshot/video", { id: id })
    end

    def delete(id, data: "all")
      @client._get("/screenshot/delete", { id: id, data: data })
    end

    # ── File-save helpers ──────────────────────────────────────────────────────

    def save_image(id, path, **params)
      write_file(path, thumbnail(id, **params))
    end

    def save_pdf(id, path)
      write_file(path, pdf(id))
    end

    def save_html(id, path)
      write_file(path, html(id))
    end

    def save_video(id, path)
      write_file(path, video(id))
    end

    def save_all(id, directory, basename: nil)
      s    = info(id)
      stem = basename || id.to_s
      dir  = directory.chomp("/")
      FileUtils.mkdir_p(dir)
      saved = { image: nil, html: nil, pdf: nil, video: nil }

      if s["status"] == "finished"
        p = "#{dir}/#{stem}.png"
        save_image(id, p)
        saved[:image] = p
      end
      if s["has_html"]
        p = "#{dir}/#{stem}.html"
        save_html(id, p)
        saved[:html] = p
      end
      if s["has_pdf"]
        p = "#{dir}/#{stem}.pdf"
        save_pdf(id, p)
        saved[:pdf] = p
      end
      if s["has_video"]
        ext = s["video_format"] || "webm"
        p   = "#{dir}/#{stem}.#{ext}"
        save_video(id, p)
        saved[:video] = p
      end
      saved
    end

    private

    def write_file(path, data)
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, data)
    end
  end

  class BatchNamespace
    def initialize(client)
      @client = client
    end

    # @param urls    [String, Array<String>] newline-separated string or array
    # @param country [String] required
    def create(urls, country, **params)
      raise ArgumentError, '"country" is required' if country.nil? || country.empty?

      content = urls.is_a?(Array) ? urls.join("\n") : urls.to_s
      body, content_type = build_multipart({ country: country }.merge(params), content)
      @client._post("/batch/create", body, content_type)
    end

    def info(id)
      @client._get("/batch/info", { id: id })
    end

    def list(**params)
      @client._get("/batch/list", params)
    end

    def download(id)
      @client._get_bytes("/batch/download", { id: id })
    end

    def save_zip(id, path)
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, download(id))
    end

    def wait_for(id, interval: 2.0, timeout: 120.0)
      deadline = Time.now + timeout
      loop do
        b = info(id)
        return b if %w[finished error].include?(b["status"])
        raise TimeoutError.new(id, (timeout * 1000).to_i) if Time.now + interval > deadline

        sleep interval
      end
    end

    private

    def build_multipart(fields, file_content)
      boundary = "ScBoundary#{Time.now.to_i}"
      body     = ""
      fields.each do |name, value|
        body += "--#{boundary}\r\n"
        body += "Content-Disposition: form-data; name=\"#{name}\"\r\n\r\n"
        body += "#{value}\r\n"
      end
      body += "--#{boundary}\r\n"
      body += "Content-Disposition: form-data; name=\"file\"; filename=\"urls.txt\"\r\n"
      body += "Content-Type: text/plain\r\n\r\n"
      body += "#{file_content}\r\n"
      body += "--#{boundary}--\r\n"
      [body, "multipart/form-data; boundary=#{boundary}"]
    end
  end

  class CrawlNamespace
    def initialize(client)
      @client = client
    end

    # @param url      [String] starting URL (required)
    # @param domain   [String] domain to crawl (required)
    # @param max_urls [Integer] maximum URLs to crawl (required)
    def create(url, domain, max_urls, **params)
      raise ArgumentError, '"url" is required' if url.nil? || url.empty?
      raise ArgumentError, '"domain" is required' if domain.nil? || domain.empty?
      raise ArgumentError, '"max_urls" is required' if max_urls.nil?

      body = JSON.generate({ url: url, domain: domain, max_urls: max_urls }.merge(params))
      @client._post("/crawl/create", body, "application/json")
    end

    def info(id)
      @client._get("/crawl/info", { id: id })
    end

    def list(**params)
      @client._get("/crawl/list", params)
    end

    def cancel(id)
      body = JSON.generate({ id: id })
      @client._post("/crawl/cancel", body, "application/json")
    end

    def wait_for(id, interval: 2.0, timeout: 120.0)
      deadline = Time.now + timeout
      loop do
        c = info(id)
        return c if %w[finished error].include?(c["status"])
        raise TimeoutError.new(id, (timeout * 1000).to_i) if Time.now + interval > deadline

        sleep interval
      end
    end
  end

  class AccountNamespace
    def initialize(client)
      @client = client
    end

    def info
      @client._get("/account/info")
    end
  end
end
