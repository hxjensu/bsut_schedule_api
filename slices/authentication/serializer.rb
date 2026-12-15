# frozen_string_literal: true

require "jsonapi/serializer"
require "active_support/core_ext/object/blank"

module Authentication
  class Serializer
    include JSONAPI::Serializer
  end
end
