# frozen_string_literal: true

module Admin
  module Authorization
    Forbidden = Class.new(StandardError)

    # Central capability-based authorization decision.
    #
    # Decision tree (short-circuits top-to-bottom):
    #   1. super_admin     → always permitted.
    #   2. action == :read → admin roles pass; self-service roles (teacher/student)
    #                        pass only for whitelisted self-service resources.
    #   3. self_service?   → non-admins may write only explicitly whitelisted
    #                        self-service operations.
    #   4. write actions   → tier lookup from Policy::WRITE_MATRIX + owner-scope check
    #                        via ScopeResolver.
    #
    # The fine-grained action symbols (:create, :update, :delete) replace the old
    # coarse :write, allowing the policy matrix to express different tiers per action
    # (e.g. kafedra_admin can :update load but not :create/:delete it).
    class Authorizer
      include Deps[resolver: "authorization.scope_resolver"]

      # Resources accessible to self-service (teacher/student) accounts.
      # Only the `Me` namespace is whitelisted; everything else is closed by default.
      # "me" acts as the resource prefix for all /admin/me/* endpoints.
      SELF_SERVICE_READABLE = %w[me me_semesters me_kafedras me_load me_schedule me_room_reservations me_schedule_wishes].freeze
      SELF_SERVICE_WRITABLE = {
        "me_room_reservations" => %i[create delete],
        "me_schedule_wishes" => %i[create]
      }.freeze
      PUBLIC_REFERENCE_READS = %w[
        faculties student_groups semesters subjects activity_types time_slots week_types
        rooms room_types buildings building_types posts academic_titles academic_degrees
        specialities
      ].freeze
      REFERENCE_MANAGED_READS = %w[room_avialabilities].freeze
      REFERENCE_WRITES = %w[
        posts academic_titles academic_degrees
        subjects activity_types time_slots week_types rooms room_types buildings building_types room_avialabilities
      ].freeze
      PUBLISH_READS = %w[schedule_events event_teachers event_rooms schedule_recommendations].freeze

      def authorize!(account, resource:, action:, params: {}, id: nil)
        if resource.to_s == "schedule_publication"
          raise Forbidden unless account.super_admin? || schedule_publication_allowed?(account, params)
          return
        end

        # A generation run contains a private snapshot and proposal. Its requester
        # owns reads, edits, cancellation and publication, including against other
        # super-administrator accounts.
        if resource.to_s == "schedule_generation_runs" && %i[read update].include?(action.to_sym) && id
          if resolver.requested_generation_run_by?(id, account.id) && schedule_run_owner?(account, id)
            return
          end
          raise Forbidden unless action.to_sym == :read && schedule_publication_allowed?(account, params.merge(id:))
          return
        end

        return if account.super_admin?

        if action == :read
          if resource.to_s == "teacher_schedule_wishes"
            raise Forbidden unless account.scheduler?
            return
          end
          return if account.scheduler?
          return if account.has_permission?(APIGeteway::Auth::PermissionGrants::CATALOG) && PUBLIC_REFERENCE_READS.include?(resource.to_s)
          return if account.has_permission?(APIGeteway::Auth::PermissionGrants::CATALOG) && REFERENCE_MANAGED_READS.include?(resource.to_s)
          return if account.has_permission?(APIGeteway::Auth::PermissionGrants::PUBLISH) &&
            PUBLISH_READS.include?(resource.to_s) && scoped_read_allowed?(account, resource, params, id)
          return if account.admin? && PUBLIC_REFERENCE_READS.include?(resource.to_s)
          return if account.admin? && scoped_read_allowed?(account, resource, params, id)
          raise Forbidden unless self_service_read_ok?(account, resource)
          return
        end

        return if self_service_write_ok?(account, resource, action)
        if account.self_service?
          catalog_editor = REFERENCE_WRITES.include?(resource.to_s) &&
            account.has_permission?(APIGeteway::Auth::PermissionGrants::CATALOG)
          raise Forbidden unless catalog_editor
        end
        raise Forbidden if resource.to_s == "teacher_schedule_wishes" && !account.scheduler?

        if resource.to_s == "teachers" && action.to_sym == :create
          groups = resolver.multi_owner_groups(resource, params, action: action)
          # A scoped kafedra admin may create a teacher only as part of a specific
          # membership in a kafedra they manage. A profile without that link would
          # leave an unowned teacher record behind.
          raise Forbidden if groups.nil? || groups.empty? || groups.any?(&:empty?)
          raise Forbidden unless groups.all? { |owners| permitted_write?(account, resource, action, owners) }
          return
        end

        if resource.to_s == "teaching_assignments"
          # The load requirement owns this assignment. The selected teacher membership
          # is only an identity link: it may belong to another kafedra and must not grant
          # profile/membership rights or block a legitimate cross-kafedra appointment.
          owners = resolve_owners(resource, id: action.to_sym == :create ? nil : id, params:)
          raise Forbidden unless permitted_write?(account, resource, action, owners)
          if action.to_sym != :create && (target_owners = resolver.reassignment_owners(resource, params))
            raise Forbidden unless permitted_write?(account, resource, action, target_owners)
          end
          return
        end

        if (groups = resolver.multi_owner_groups(resource, params, action: action))
          raise Forbidden unless groups.all? { |owners| permitted_write?(account, resource, action, owners) }
        else
          owners = resolve_owners(resource, id: id, params: params)
          raise Forbidden unless permitted_write?(account, resource, action, owners)
        end

        authorize_reassignment!(account, resource, action, params) if id
      end

      private

      # -----------------------------------------------------------------------
      # Self-service read guard
      # -----------------------------------------------------------------------

      def self_service_read_ok?(account, resource)
        account.self_service? && SELF_SERVICE_READABLE.include?(resource.to_s)
      end

      def self_service_write_ok?(account, resource, action)
        account.teacher? && SELF_SERVICE_WRITABLE.fetch(resource.to_s, []).include?(action.to_sym)
      end

      # -----------------------------------------------------------------------
      # Write-permission decision
      # -----------------------------------------------------------------------

      def permitted_write?(account, resource, action, owners)
        tier = Policy.tier_for(resource, action)

        case tier
        when Policy::GLOBAL
          REFERENCE_WRITES.include?(resource.to_s) &&
            account.has_permission?(APIGeteway::Auth::PermissionGrants::CATALOG)
        when Policy::FACULTY  then faculty_writer?(account, owners)
        when Policy::KAFEDRA  then kafedra_writer?(account, resource, owners)
        when Policy::SCHEDULE then schedule_writer?(account, resource, owners)
        else false
        end
      end

      # -----------------------------------------------------------------------
      # Tier-level helpers
      # -----------------------------------------------------------------------

      def faculty_writer?(account, owners)
        return false unless account.faculty_admin?

        owners.any? { |o| o.faculty? && account.scopes_faculty?(o.faculty_id) }
      end

      def kafedra_writer?(account, resource, owners)
        # A freshly created teacher row has no kafedra owner yet (the link is established
        # via teacher_on_kafedras). Allow scoped admins to create it; the real boundary is
        # enforced when the junction row is added (which has a concrete owner).
        return true if owners.empty? && creatable_without_owner?(resource)

        (account.kafedra_admin? && owners.any? { |o| o.kafedra? && account.scopes_kafedra?(o.kafedra_id) }) ||
          (account.faculty_admin? && owners.any? { |o| o.faculty? && account.scopes_faculty?(o.faculty_id) })
      end

      def schedule_writer?(account, resource, owners)
        # scheduler has globally unrestricted write access to schedule-tier resources.
        return true if account.scheduler?

        # Faculty admins may edit their faculty timetable; kafedra admins do not edit
        # schedule data.
        faculty_writer?(account, owners)
      end

      def scoped_read_allowed?(account, resource, params, id)
        owners = id ? resolver.owners_for(resource, id) : requested_read_owners(resource, params)
        return false if owners.empty?

        permitted = lambda do |owner|
          (account.has_permission?(APIGeteway::Auth::PermissionGrants::PUBLISH) &&
            account.permission_scope?(APIGeteway::Auth::PermissionGrants::PUBLISH, owner)) ||
            (account.faculty_admin? && owner.faculty? && account.scopes_faculty?(owner.faculty_id)) ||
            (account.kafedra_admin? && owner.kafedra? && account.scopes_kafedra?(owner.kafedra_id))
        end
        id ? owners.any?(&permitted) : owners.all?(&permitted)
      end

      def requested_read_owners(resource, params)
        values = params.to_h.transform_keys(&:to_sym)
        nested = values[:id].is_a?(Hash) ? values[:id] : values
        values = nested.transform_keys(&:to_sym)
        if values[:kafedra_id].to_i.positive?
          return resolver.owners_for("kafedras", values[:kafedra_id])
        end
        if values[:faculty_id].to_i.positive?
          return [Admin::Authorization::Owner.new(faculty_id: values[:faculty_id].to_i)]
        end
        if values[:student_group_semester_id].to_i.positive?
          return resolver.owners_for("student_group_semesters", values[:student_group_semester_id])
        end
        group_id = values[:student_group_id] || values[:group_id]
        return resolver.owners_for("student_groups", group_id) if group_id.to_i.positive?
        return resolver.owners_for("teachers", values[:teacher_id]) if values[:teacher_id].to_i.positive?

        group_ids = Array(values[:group_ids] || values[:groups]).filter_map do |value|
          Integer(value, exception: false)
        end.select(&:positive?)
        return group_ids.flat_map { |value| resolver.owners_for("student_groups", value) } if group_ids.any?

        resolver.owners_from_params(resource, values)
      rescue TypeError
        []
      end

      def schedule_publication_allowed?(account, params)
        return false unless account.has_permission?(APIGeteway::Auth::PermissionGrants::PUBLISH)

        groups = resolver.publication_owner_groups(params)
        return false if groups.empty?

        groups.all? do |owners|
          !owners.empty? && owners.any? do |owner|
            account.permission_scope?(APIGeteway::Auth::PermissionGrants::PUBLISH, owner)
          end
        end
      end

      def schedule_run_owner?(account, run_id)
        return true if account.scheduler?

        owners = resolver.generation_run_owner_groups(run_id)
        !owners.empty? && owners.all? do |group|
          !group.empty? && group.all? do |owner|
            (account.faculty_admin? && owner.faculty? && account.scopes_faculty?(owner.faculty_id))
          end
        end
      end

      # -----------------------------------------------------------------------
      # Reassignment guard — an update that moves a resource under a *different*
      # faculty/kafedra FK must be authorized against the target owner too, not just
      # the current one, or a scoped admin could pull other kafedras' resources into
      # their own scope (or exile their own into a kafedra nobody manages).
      # -----------------------------------------------------------------------

      def authorize_reassignment!(account, resource, action, params)
        target_owners = resolver.reassignment_owners(resource, params)
        return if target_owners.nil? # request body doesn't touch a reassignable FK

        raise Forbidden unless permitted_write?(account, resource, action, target_owners)
      end

      # -----------------------------------------------------------------------
      # Owner resolution
      # -----------------------------------------------------------------------

      def resolve_owners(resource, id:, params:)
        if id
          resolver.owners_for(resource, id)
        else
          resolver.owners_from_params(resource, params)
        end
      end

      OWNERLESS_CREATABLE = %w[teachers uploads_media student_group_semester_load].freeze

      def creatable_without_owner?(resource)
        OWNERLESS_CREATABLE.include?(resource.to_s)
      end
    end
  end
end
