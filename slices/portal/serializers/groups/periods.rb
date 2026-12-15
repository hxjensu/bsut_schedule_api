# frozen_string_literal: true

class Portal::Serializers::Groups::Periods
  def call(resource)
    {
      group_semester_id: resource[:group_semester_id],
      periods: resource[:periods].map { |p| period_hash(p) }
    }.to_json
  end

  private

  def period_hash(p)
    { period_kind: p[:period_kind], start_date: p[:start_date].to_s, end_date: p[:end_date].to_s }
  end
end
