# frozen_string_literal: true

ROM::SQL.migration do
  up do
    create_table :map_buildings do
      primary_key :id
      foreign_key :building_id, :buildings, null: true, on_delete: :set_null, unique: true
      column :code, String, null: false, unique: true
      column :srid, Integer, default: 3857, null: false
      column :geom, 'geometry(Polygon, 3857)'
      column :geom_4326, 'geometry(Polygon, 4326)', generated_always_as: Sequel.lit("ST_Transform(geom, 4326)::geometry(Polygon, 4326)")
    end

    create_table :floors do
      primary_key :id, type: :Bignum
      column :level, Integer
      column :name, String
      column :elevation_m, BigDecimal, size: [10, 3], default: 0
      index :level, unique: true, name: :uq_floor_level
    end

    create_table :map_rooms do
      primary_key :id
      foreign_key :room_id, :rooms, null: true, on_delete: :set_null, unique: true
      foreign_key :map_building_id, :map_buildings, on_delete: :cascade
      foreign_key :floor_id, :floors, on_delete: :restrict

      column :source_fid, :Bignum
      column :properties, :jsonb, default: '{}'

      # Почему два 3857 и 4326
      # 4326 учитывает искажение земли и подходит для gps и координатных подсчетов
      # 3857 проекция кривизны земли на плоскость, что значит хорошо считать в плоском пространстве по типу расчета растоний и прочего
      column :geom, 'geometry(MultiPolygon, 3857)'
      column :geom_4326, 'geometry(MultiPolygon, 4326)',
      generated_always_as: Sequel.lit("ST_Transform(geom, 4326)::geometry(MultiPolygon, 4326)") # генерируемые столбцы
      # то есть у нас есть :geom столбец, на основе которого автоматически генерируется стоолбец geom_4326 автоматически переводя в дргую систему координат
      column :centroid, 'geometry(Point, 3857)',
      generated_always_as: Sequel.lit("ST_PointOnSurface(geom)::geometry(Point, 3857)")
      column :centroid_4326, 'geometry(Point, 4326)',
      generated_always_as: Sequel.lit("ST_Transform(ST_PointOnSurface(geom), 4326)::geometry(Point, 4326)")

      index :floor_id, name: :idx_map_rooms_floor_id
      index :properties, type: :gin, name: :idx_map_rooms_properties
      index :geom, type: :gist, name: :idx_map_rooms_geom
      index :centroid, type: :gist, name: :idx_map_rooms_centroid
    end

    create_table :vertical_transitions do
      primary_key :id, type: :Bignum
      foreign_key :floor_id, :floors, on_delete: :restrict

      column :source_fid, :Bignum
      column :group_id, Integer
      column :transition_type, String, default: 'stair'
      column :name, String
      column :properties, :jsonb, default: '{}'
      column :geom, 'geometry(Point, 3857)'
      column :geom_4326, 'geometry(Point, 4326)', generated_always_as: Sequel.lit("ST_Transform(geom, 4326)::geometry(Point, 4326)")

      index [:floor_id, :group_id, :transition_type], unique: true, name: :uq_transition_group
      index :floor_id
      index :group_id
      index :geom, type: :gist
    end

    create_table :virtual_layers do
      primary_key :id, type: :Bignum
      foreign_key :floor_id, :floors, on_delete: :set_null

      column :source_fid, :Bignum
      column :layer_name, String, default: 'default'
      column :properties, :jsonb, default: '{}'
      column :geom, 'geometry(Geometry, 3857)'
      column :geom_4326, 'geometry(Geometry, 4326)', generated_always_as: Sequel.lit("ST_Transform(geom, 4326)::geometry(Geometry, 4326)")

      index :floor_id
      index :geom, type: :gist
      index :layer_name
      index :properties, type: :gin
    end


    create_table :floor_edge_collections do
      primary_key :id, type: :Bignum
      foreign_key :floor_id, :floors, on_delete: :set_null

      column :source_fid, :Bignum
      column :properties, :jsonb, default: '{}'
      column :geom, 'geometry(MultiLineString, 3857)'
      column :geom_4326, 'geometry(MultiLineString, 4326)', generated_always_as: Sequel.lit("ST_Transform(geom, 4326)::geometry(MultiLineString, 4326)")

      index :floor_id
      index :geom, type: :gist
      index :properties, type: :gin
    end

    create_table :vertices do
      primary_key :id, type: :Bignum
      foreign_key :floor_id, :floors, on_delete: :restrict

      column :coord_hash, String
      column :geom, 'geometry(PointZ, 3857)'
      column :geom_2d, 'geometry(Point, 3857)', generated_always_as: Sequel.lit("ST_Force2D(geom)::geometry(Point, 3857)")
      column :geom_4326, 'geometry(Point, 4326)', generated_always_as: Sequel.lit("ST_Transform(ST_Force2D(geom), 4326)::geometry(Point, 4326)")

      index :coord_hash, unique: true, name: :uq_vertices_coord
      index :floor_id
      index :geom_2d, type: :gist
    end

    create_table :edges do
      primary_key :id, type: :Bignum
      foreign_key :source, :vertices, on_delete: :cascade
      foreign_key :target, :vertices, on_delete: :cascade
      foreign_key :floor_from_id, :floors, on_delete: :restrict
      foreign_key :floor_to_id, :floors, on_delete: :restrict

      column :edge_type, String
      column :group_id, Integer
      column :weight, Float
      column :reverse_weight, Float
      column :properties, :jsonb, default: '{}'
      column :geom, 'geometry(LineStringZ, 3857)'
      column :geom_2d, 'geometry(LineString, 3857)', generated_always_as: Sequel.lit("ST_Force2D(geom)::geometry(LineString, 3857)")
      column :geom_4326, 'geometry(LineString, 4326)', generated_always_as: Sequel.lit("ST_Transform(ST_Force2D(geom), 4326)::geometry(LineString, 4326)")

      index :source
      index :target
      index :floor_from_id
      index :floor_to_id
      index :edge_type
      index :group_id
      index :geom_2d, type: :gist
      index :properties, type: :gin
    end

    create_table :map_room_graph_links do
      foreign_key :map_room_id, :map_rooms, on_delete: :cascade, primary_key: true
      foreign_key :vertex_id, :vertices, on_delete: :restrict
      column :snap_distance_m, Float
    end
  end
  down do
    drop_table? :map_room_graph_links, cascade: true
    drop_table? :edges, cascade: true
    drop_table? :vertices, cascade: true
    drop_table? :floor_edge_collections, cascade: true
    drop_table? :virtual_layers, cascade: true
    drop_table? :vertical_transitions, cascade: true
    drop_table? :map_rooms, cascade: true
    drop_table? :map_buildings, cascade: true
    drop_table? :floors, cascade: true
  end
end