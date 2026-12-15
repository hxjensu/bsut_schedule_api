# frozen_string_literal: true

# config/providers/observability.rb registers "observability_sink" manually
# inside its `start` block rather than via path-based component
# auto-registration, so nothing triggers dry-system to boot it under
# `hanami/prepare`'s lazy loading (unlike a full `hanami server` boot, which
# starts every provider up front). Every request goes through
# APIGeteway::Observability::AccessLogger, which resolves this key
# unconditionally — including on the success path — so without starting the
# provider ahead of time, every request-spec HTTP call fails with
# `Dry::Core::Container::KeyError: key not found: "observability_sink"`.
RSpec.configure do |config|
  config.before(:suite) do
    Hanami.app.start(:observability)
  end
end
