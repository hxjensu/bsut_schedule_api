# frozen_string_literal: true

module APIGeteway
  module Media
    # Raised by any sanitizer or the orchestrating SanitizeMediaFile service
    # when a file is deemed unsafe or processing fails unrecoverably.
    # Caught by the service and translated into Failure([:rejected, reason]).
    class SanitizationError < StandardError; end
  end
end
