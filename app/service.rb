# auto_register: false
# frozen_string_literal: true

module APIGeteway
  # Thin base class for Service Objects — the orchestration layer between
  # actions and the domain (repos, Shrine, Redis, external ports).
  #
  # Inherits from Dry::Operation so subclasses can use `step` to compose
  # named sub-operations with automatic Failure short-circuiting:
  #
  #   class MyService < APIGeteway::Service
  #     include Deps["repos.thing_repo", dispatcher: "background.dispatcher"]
  #
  #     def call(params)
  #       step validate(params)
  #       step persist(params)
  #       step schedule_background_work(params)
  #     end
  #   end
  #
  # The `dispatcher` dep is the Phase-1 synchronous BackgroundDispatcher.
  # Swapping it for an async/fiber or Ractor-based dispatcher in Phase 2
  # requires only changing the provider — no service code changes.
  #
  # IMPORTANT — Dry::Operation wrapping contract:
  #   Dry::Operation auto-prepends `call` with `steps { Success(super(...)) }`.
  #   This means:
  #   - Return plain (non-monad) values for the happy path — Dry::Operation
  #     wraps them in Success automatically.
  #   - Use `throw_failure Failure(...)` (NOT `return Failure(...)`) for early
  #     exits. `throw_failure` uses throw/catch to bypass the Success() wrap;
  #     `return Failure(...)` exits normally and produces Success(Failure(...)).
  #   - Use `throw_failure` inside rescue blocks too — `throw` propagates
  #     through rescue, unlike raise/rescue which would be caught.
  class Service < Dry::Operation
    include Dry::Monads[:result]
  end
end
