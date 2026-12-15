# frozen_string_literal: true

ROM::SQL.migration do
  change do
    alter_table :schedule_events do
      # Создаем составной индекс для максимально быстрого поиска
      add_index [:room_id, :time_slot_id, :week_type_id, :day_of_week], 
                name: :idx_schedule_events_occupancy
    end
  end
end