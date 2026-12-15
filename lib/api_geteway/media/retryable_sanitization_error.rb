# frozen_string_literal: true

module APIGeteway
  module Media
    # Raised when a sanitization step fails due to a transient/environmental
    # condition — the scanner is unavailable, a subprocess timed out, or an
    # I/O error occurred reading/writing to object storage.
    #
    # The job will be rescheduled with exponential backoff until it either
    # succeeds or exhausts its retry budget, at which point it is terminally
    # rejected.
    #
    # Contrast with SanitizationError: that error means the *file* is unsafe
    # or structurally unprocessable — retrying will always produce the same
    # result.  RetryableSanitizationError means the *environment* is the
    # problem, not the file.
    class RetryableSanitizationError < StandardError; end
  end
end
