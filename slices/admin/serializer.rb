require "jsonapi/serializer"
require "active_support/core_ext/object/blank"

module Admin
  class Serializer
    include JSONAPI::Serializer
  end
end