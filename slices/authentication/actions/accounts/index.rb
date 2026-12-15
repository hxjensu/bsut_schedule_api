# frozen_string_literal: true

module Authentication
  module Actions
    module Accounts
      # GET /auth/accounts — super_admin lists accounts (password_digest never exposed).
      class Index < Authentication::AuthenticatedAction
        include Deps[repo: "repos.account_repo"]

        params do
          optional(:page).value(:integer, gt?: 0)
          optional(:per_page).value(:integer, gt?: 0, lteq?: 100)
          optional(:q).maybe(:string, max_size?: 120)
          optional(:role).value(:string, included_in?: %w[super_admin faculty_admin kafedra_admin scheduler teacher student])
          optional(:status).value(:string, included_in?: %w[active disabled])
        end

        def handle(request, response)
          require_role!("super_admin")
          halt 422 unless request.params.valid?

          list = repo.all_recent(
            page: request.params[:page] || 1,
            per_page: request.params[:per_page] || 20,
            query: request.params[:q], role: request.params[:role], status: request.params[:status]
          )
          scope_rows = list.flat_map(&:account_scopes)
          teacher_ids = list.filter_map(&:teacher_id).uniq
          faculty_ids = scope_rows.filter_map(&:faculty_id).uniq
          kafedra_ids = scope_rows.filter_map(&:kafedra_id).uniq
          permission_grants = list.flat_map(&:permission_grants)
          grant_faculty_ids = permission_grants.select { |grant| grant[:scope_type] == "faculty" }.map { |grant| grant[:scope_id] }.uniq
          grant_kafedra_ids = permission_grants.select { |grant| grant[:scope_type] == "kafedra" }.map { |grant| grant[:scope_id] }.uniq
          faculty_names = Admin::Slice["relations.faculties"].where(id: faculty_ids).to_a.to_h do |row|
            [row[:id], row[:short_name].to_s.empty? ? row[:name] : row[:short_name]]
          end
          kafedra_names = Admin::Slice["relations.kafedras"].where(id: kafedra_ids).to_a.to_h do |row|
            [row[:id], row[:short_name].to_s.empty? ? row[:name] : row[:short_name]]
          end
          grant_faculty_names = Admin::Slice["relations.faculties"].where(id: grant_faculty_ids).to_a.to_h do |row|
            [row[:id], row[:short_name].to_s.empty? ? row[:name] : row[:short_name]]
          end
          grant_kafedra_names = Admin::Slice["relations.kafedras"].where(id: grant_kafedra_ids).to_a.to_h do |row|
            [row[:id], row[:short_name].to_s.empty? ? row[:name] : row[:short_name]]
          end
          teacher_names = Admin::Slice["relations.teachers"].where(id: teacher_ids).to_a.to_h do |row|
            name = [row[:last_name], row[:first_name], row[:middle_name]].compact.join(" ").strip
            [row[:id], name.empty? ? row[:name] : name]
          end

          render_serialized(
            response,
            Authentication::Serializers::AccountSerializer,
            list,
            options: { params: { faculty_names:, kafedra_names:, teacher_names:, grant_faculty_names:, grant_kafedra_names: } }
          )
        end
      end
    end
  end
end
