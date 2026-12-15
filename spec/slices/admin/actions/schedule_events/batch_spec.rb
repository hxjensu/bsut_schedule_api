# frozen_string_literal: true

# Same load-order hazard as spec/slices/admin/actions/schedule_events/destroy_spec.rb:
# this is another spec that references an Admin::Action-descending class constant
# (`RSpec.describe Admin::Actions::ScheduleEvents::Batch`) at file-load time, before the
# db.rom provider has booted. app/action.rb's class body does
# `handle_exception PG::Error => ...` without requiring "pg" itself. Requiring "pg" here
# avoids a load-order NameError (`uninitialized constant APIGeteway::Action::PG`) when this
# file is the first Admin::Action-descending spec loaded in a given run.
require "pg"

# APIGeteway::PresenterContext (app/presenter_context.rb) is Zeitwerk-autoloaded by the app,
# same as Admin::Action itself — no manual require needed for the class constant used below.

# No existing spec anywhere in this codebase exercises the `present(request, response,
# presenter, resource)` action helper (grep across spec/ for `rack.url_scheme`, `PATH_INFO`,
# and `build_presenter_context` turned up nothing), and TransfersIndex — the action the task
# brief names as the closest precedent — has no spec file of its own either. So the double
# conventions below are built directly from the real implementation in
# slices/admin/actions/concerns/response_helpers.rb#present, not copied from an existing spec:
#   - `resource` (the events array) is an Array, so `present` takes its pagination branch:
#     it JSON-parses the presenter's returned string, reads `request.params[:page]` /
#     `[:per_page]` (a plain Hash responds fine to arbitrary key lookups, returning nil),
#     and calls `ctx.url(request.env.fetch("PATH_INFO", "/"))` — so `request.env` must
#     respond to `#fetch` with a default; a plain (real) Hash satisfies rack.url_scheme /
#     HTTP_HOST / PATH_INFO lookups without any explicit stubbing.
#   - `build_presenter_context` also calls `current_account` (defined in
#     APIGeteway::Auth::TokenResolver as a bare Thread.current read — safe to call
#     unauthenticated, returns nil) and `authorizer` (a Deps-injected reader) on the action
#     itself, then constructs a real `APIGeteway::PresenterContext` (a `Data.define`, not a
#     double) — so `presenter.call` is expected `with(events, context: an_instance_of(...))`.
#   - `present` also assigns `response.format=`, `response.status=`, and `response.body=`
#     (the Array branch never touches audit-snapshot state), so all three must be stubbed.

RSpec.describe Admin::Actions::ScheduleEvents::Batch do
  subject(:action) { described_class.new(repo: repo, presenter: presenter) }

  let(:repo)      { double("repo") }
  let(:presenter) { double("presenter") }

  it "presents whatever batch_events returns for the requested id, same shape as the index presenter" do
    events = [double("event", id: 1), double("event", id: 2)]
    allow(repo).to receive(:batch_events).with(1).and_return(events)
    expect(presenter).to receive(:call)
      .with(events, context: an_instance_of(APIGeteway::PresenterContext))
      .and_return('{"data":[]}')

    request  = double("request", params: { id: "1" }, env: {})
    response = double("response")
    allow(response).to receive(:format=)
    allow(response).to receive(:status=)
    allow(response).to receive(:body=)

    action.handle(request, response)

    expect(response).to have_received(:status=).with(200)
    expect(response).to have_received(:body=) do |json|
      expect(JSON.parse(json)).to include("data" => [])
    end
  end
end
