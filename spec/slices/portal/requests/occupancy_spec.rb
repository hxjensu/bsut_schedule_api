# frozen_string_literal: true

RSpec.describe "Room availability endpoints", type: :request do
  describe "legacy public room occupancy route" do
    it "is no longer exposed" do
      get "/public/rooms/1/occupancy"

      expect(last_response.status).to eq(404)
    end
  end

  describe "GET /public/schedule/rooms" do
    it "requires room ids and a date" do
      get "/public/schedule/rooms"

      expect(last_response.status).to eq(422)
    end

    it "returns the public room schedule payload for valid query parameters" do
      get "/public/schedule/rooms?room_ids[]=1&date=2026-12-04"

      expect(last_response.status).to eq(200)
      expect(JSON.parse(last_response.body)["data"]).to be_an(Array)
    end

    it "rejects an invalid date" do
      get "/public/schedule/rooms?room_ids[]=1&date=not-a-date"

      expect(last_response.status).to eq(422)
    end
  end

  describe "GET /admin/rooms/:room_id/occupancy" do
    it "requires an authenticated administrator" do
      get "/admin/rooms/1/occupancy"

      expect(last_response.status).to eq(401)
    end
  end
end
