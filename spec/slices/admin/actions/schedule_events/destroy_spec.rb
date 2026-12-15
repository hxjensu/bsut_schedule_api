# frozen_string_literal: true

# `require "pg"` up front: this is the first spec anywhere in the codebase that references
# an Admin::Action-descending class constant (`RSpec.describe Admin::Actions::ScheduleEvents::Destroy`)
# at file-load time, before the db.rom provider has booted. app/action.rb's class body does
# `handle_exception PG::Error => ...` without requiring "pg" itself (it has always relied on
# the db provider having required it first, which normally happens in the `before(:suite)`
# DB-cleaning hook — but that hook runs AFTER all spec files are collected/loaded, i.e. too
# late for a bare `describe SomeActionClass do`). Requiring "pg" here avoids a load-order
# NameError (`uninitialized constant APIGeteway::Action::PG`) without touching app/action.rb,
# which is out of scope for this task.
require "pg"

# No pre-existing action-level spec exists anywhere in this codebase to anchor doubles on
# (spec/slices/admin/actions/ is empty; spec/slices/admin/action_spec.rb is an `xit "works"`
# stub). This spec follows the brief's own sketch, cross-checked against:
#   - slices/admin/action.rb + actions/concerns/contract_runner.rb for how
#     `validate_or_render(contract, params, response)` actually consumes request/response.
#   - slices/admin/contracts/schedule_events/destroy_contract.rb (real contract, not a
#     double — confirms `required(:id).value(:integer)` coerces the doubled string "1"/"999").
#   - spec/slices/admin/scheduling/create_schedule_event_for_stream_spec.rb for the
#     `notify.semester_id_for` / `notify.enqueue_for(hash_including(...))` double convention.

RSpec.describe Admin::Actions::ScheduleEvents::Destroy do
  subject(:action) { described_class.new(repo: repo, notify: notify, validation_contract: Admin::Contracts::ScheduleEvents::DestroyContract.new) }

  let(:repo)   { double("repo") }
  let(:notify) { double("notify") }
  let(:admin_account) { APIGeteway::Auth::CurrentAccount.new(id: 1, role: "super_admin") }

  def event_double(id, load_requirement_id:)
    double("event", id: id, load_requirement_id: load_requirement_id, to_h: { id: id })
  end

  before do
    allow(repo).to receive(:transaction) { |&b| b.call }
    allow(repo).to receive(:with_placement_lock) { |&b| b.call }
    Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY] = admin_account
    allow(notify).to receive(:semester_id_for).and_return(3)
    allow(notify).to receive(:enqueue_for)
  end

  after do
    Thread.current[APIGeteway::Auth::TokenResolver::CURRENT_ACCOUNT_KEY] = nil
  end

  it "deletes every row in the batch, not just the requested id" do
    a = event_double(1, load_requirement_id: 10)
    b = event_double(2, load_requirement_id: 11)
    allow(repo).to receive(:batch_events).with(1).and_return([a, b])
    expect(repo).to receive(:delete).with(1)
    expect(repo).to receive(:delete).with(2)

    request  = double("request", params: { id: "1" })
    response = double("response", status: nil, body: nil)
    allow(request.params).to receive(:to_h).and_return(id: "1")
    allow(response).to receive(:status=)
    action.handle(request, response)
  end

  it "notifies once per deleted row's own load_requirement_id (not collapsed to one)" do
    a = event_double(1, load_requirement_id: 10)
    b = event_double(2, load_requirement_id: 11)
    allow(repo).to receive(:batch_events).with(1).and_return([a, b])
    allow(repo).to receive(:delete)
    expect(notify).to receive(:enqueue_for).with(hash_including(load_requirement_id: 10))
    expect(notify).to receive(:enqueue_for).with(hash_including(load_requirement_id: 11))

    request  = double("request", params: { id: "1" })
    response = double("response", status: nil, body: nil)
    allow(request.params).to receive(:to_h).and_return(id: "1")
    allow(response).to receive(:status=)
    action.handle(request, response)
  end

  it "deletes all rows inside one placement lock (atomic batch delete)" do
    a = event_double(1, load_requirement_id: 10)
    b = event_double(2, load_requirement_id: 11)
    allow(repo).to receive(:batch_events).with(1).and_return([a, b])
    allow(repo).to receive(:delete)
    expect(repo).to receive(:with_placement_lock).once.and_yield

    request  = double("request", params: { id: "1" })
    response = double("response", status: nil, body: nil)
    allow(request.params).to receive(:to_h).and_return(id: "1")
    allow(response).to receive(:status=)
    action.handle(request, response)
  end

  it "audits the pre-delete state of the PRIMARILY REQUESTED row, not an arbitrary batch member" do
    a = event_double(1, load_requirement_id: 10)
    b = event_double(2, load_requirement_id: 11)
    allow(repo).to receive(:batch_events).with(2).and_return([a, b])
    allow(repo).to receive(:delete)

    request  = double("request", params: { id: "2" })
    response = double("response", status: nil, body: nil)
    allow(request.params).to receive(:to_h).and_return(id: "2")
    allow(response).to receive(:status=)
    action.handle(request, response)

    expect(Thread.current[Admin::Actions::Concerns::Authorization::AUDIT_BEFORE_DATA_KEY]).to eq(id: 2)
  end

  it "returns 204 on success (batch of one behaves exactly as a single delete)" do
    a = event_double(1, load_requirement_id: 10)
    allow(repo).to receive(:batch_events).with(1).and_return([a])
    expect(repo).to receive(:delete).with(1).once
    expect(notify).to receive(:enqueue_for).once.with(hash_including(load_requirement_id: 10))

    request  = double("request", params: { id: "1" })
    response = double("response", status: nil, body: nil)
    allow(request.params).to receive(:to_h).and_return(id: "1")
    expect(response).to receive(:status=).with(204)
    action.handle(request, response)
  end

  it "404s when the batch is empty (id doesn't exist), with no deletes and no notifications" do
    allow(repo).to receive(:batch_events).with(999).and_return([])
    expect(repo).not_to receive(:delete)
    expect(notify).not_to receive(:enqueue_for)

    request  = double("request", params: { id: "999" })
    response = double("response")
    allow(request.params).to receive(:to_h).and_return(id: "999")
    expect(response).to receive(:status=).with(404)
    expect(response).to receive(:body=)
    action.handle(request, response)
  end
end
