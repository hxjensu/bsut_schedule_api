# frozen_string_literal: true

Hanami.app.register_provider(:background) do
  prepare do
    require "api_geteway/background/dispatcher"
  end

  start do
    register "background.dispatcher", APIGeteway::Background::Dispatcher.new(logger: target["logger"])
  end
end
