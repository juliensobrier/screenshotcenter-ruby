module ScreenshotCenter
  # Base error class for all ScreenshotCenter exceptions.
  class Error < StandardError; end

  # Raised when the API returns a non-2xx status or success: false.
  class ApiError < Error
    attr_reader :status, :code, :fields

    def initialize(message, status:, code: nil, fields: {})
      super(message)
      @status = status
      @code   = code
      @fields = fields || {}
    end
  end

  # Raised by +wait_for+ when polling exceeds the timeout.
  class TimeoutError < Error
    attr_reader :screenshot_id, :timeout_ms

    def initialize(screenshot_id, timeout_ms)
      super("Screenshot #{screenshot_id} did not complete within #{timeout_ms}ms")
      @screenshot_id = screenshot_id
      @timeout_ms    = timeout_ms
    end
  end

  # Raised by +wait_for+ when the screenshot status is "error".
  class ScreenshotFailedError < Error
    attr_reader :screenshot_id, :reason

    def initialize(screenshot_id, reason = nil)
      super("Screenshot #{screenshot_id} failed: #{reason || 'unknown error'}")
      @screenshot_id = screenshot_id
      @reason        = reason
    end
  end
end
