# auto_register: false
# frozen_string_literal: true

require "hanami/action"
require "dry/monads"
require "pg"
require "api_geteway/actions/concerns/error_handling"

module APIGeteway
  class Action < Hanami::Action
    include Dry::Monads[:result]
    include APIGeteway::Actions::Concerns::ErrorHandling

    handle_exception ROM::SQL::UniqueConstraintError => :handle_unique_violation
    # Two distinct hierarchies can surface a raw driver failure: Sequel wraps errors it
    # catches during query *execution* as Sequel::DatabaseError, but errors raised while
    # just building SQL client-side (e.g. `PG::Error` from `escape_string` on a malformed
    # byte sequence) reach here as the native pg exception, unwrapped.
    handle_exception PG::Error                       => :handle_database_error
    handle_exception Sequel::DatabaseError           => :handle_database_error
    handle_exception StandardError                  => :handle_standard_error
  end
end
