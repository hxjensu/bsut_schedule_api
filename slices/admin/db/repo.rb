# frozen_string_literal: true

module Admin
  module DB
    class Repo < APIGeteway::DB::Repo
      # These helpers orchestrate a write then re-read so that every mutation
      # (create or update) returns a fully-hydrated aggregate root — identical
      # to what index/show read methods return.
      #
      # `aggregate` defaults to the bare root relation (the repo's inferred
      # ROM root — e.g. `week_types` for WeekTypeRepo). Repos whose serializer
      # embeds associations override it privately to apply a combine-graph via
      # `root.combine(*paths_to_combine(...))`. Simple tables are their own
      # aggregate root with no child entities, so the bare relation is correct
      # and no override is needed.

      # Columns the persistence layer owns and a client may never set: the primary
      # key and lifecycle timestamps. Stripped from every write so request bodies
      # cannot inject a chosen id (sequence desync / PK-collision DoS) or forge the
      # audit timeline. Contracts whitelist the domain fields; this guards the rest.
      PROTECTED_WRITE_ATTRS = %i[id created_at updated_at].freeze

      def fetch(id)
        aggregate.by_pk(id).one
      end

      def create_with_associations(attrs)
        fetch(create(writable(attrs)).id)
      end

      def update_with_associations(id, attrs)
        update(id, writable(attrs))
        fetch(id)
      end

      # Drops server-owned columns from a write payload. Public so the few actions
      # that write outside the *_with_associations helpers (bulk transactions) can
      # apply the same guard.
      def writable(attrs)
        attrs.to_h.reject { |key, _| PROTECTED_WRITE_ATTRS.include?(key.to_sym) }
      end

      private

      # Converts jsonapi-serializer dot-notation include paths (e.g. "a.b.c")
      # into ROM SQL combine arguments recursively, supporting arbitrary depth.
      # Examples:
      #   ["room", "event_teachers", "event_teachers.teacher_on_kafedra"]
      #   → [:room, { event_teachers: [:teacher_on_kafedra] }]
      #
      #   ["sgs.semester", "sgs.student_group", "sgs.student_group.speciality"]
      #   → [{ sgs: [:semester, { student_group: [:speciality] }] }]

      # Default aggregate root: the bare ROM root relation for this repo.
      # Repos with association graphs override this to return
      # `root.combine(*paths_to_combine(...))`.
      def aggregate
        root
      end

      def paths_to_combine(paths)
        groups  = Hash.new { |h, k| h[k] = [] }
        leaves  = []

        paths.each do |path|
          head, tail = path.to_s.split(".", 2)
          if tail.nil?
            leaves << head.to_sym
          else
            groups[head.to_sym] << tail
          end
        end

        # Leaves that are ALSO parents are subsumed into the hash form below.
        result = leaves.reject { |s| groups.key?(s) }
        groups.each { |parent, child_paths| result << { parent => paths_to_combine(child_paths) } }
        result
      end
    end
  end
end
