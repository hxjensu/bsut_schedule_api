# frozen_string_literal: true

module Admin
  module Serializers
    # POST /admin/views/refresh — synthetic single resource wrapping the
    # refresh operation's result, so the response matches the {data: ...}
    # envelope used everywhere else instead of a bare JSON string.
    class ViewRefreshSerializer < Admin::Serializer
      set_type :view_refresh
      set_id { "current" }

      attributes :status
    end
  end
end
