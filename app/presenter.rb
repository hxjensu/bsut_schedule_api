# auto_register: false
# frozen_string_literal: true

module APIGeteway
  # Base class for all slice presenters.
  #
  # A Presenter is a single-responsibility callable that:
  #   1. Serializes a resource (or collection) to a JSON:API hash
  #   2. Injects per-item `links` (HATEOAS self links)
  #   3. Injects top-level `meta.actions` — affordances filtered by the
  #      caller's RBAC scope so clients discover only what they're allowed to do
  #
  # DSL (define at subclass level):
  #
  #   serializer SomeSerializer             # jsonapi-serializer class to drive
  #   includes "assoc_a", "assoc_b.nested"  # combine-graph + serializer include:
  #   link(:self) { |item, ctx| ctx.url("/resource/#{item.id}") }
  #   affordance :create, scope: "resource:create", href: "/resource",    method: "POST"
  #   affordance :update, scope: "resource:update", href: "/resource/:id", method: "PATCH"
  #
  # Usage (same protocol as existing `Serializers::X::Index` wrappers):
  #
  #   presenter.call(resource)                        # no HATEOAS (no context)
  #   presenter.call(resource, context: ctx)          # full HATEOAS
  class Presenter
    # ── DSL ────────────────────────────────────────────────────────────────────

    class << self
      def serializer(klass = nil)
        @serializer_class = klass if klass
        @serializer_class
      end

      # Declare the association include-graph used both for serializer options
      # and for the repo combine-graph (single source of truth).
      def includes(*paths)
        @combine_graph = paths.flatten.map(&:to_s) if paths.any?
        @combine_graph || []
      end
      alias combine_graph includes

      # Per-item link injected into each `data[]` node.
      # Block receives (item, context).
      def link(name, &block)
        (@link_definitions ||= []) << { name: name, block: block }
      end

      # Top-level affordance (meta.actions).  Only rendered when context grants
      # the matching scope.  `href` may contain `:id` as a URI-template token.
      def affordance(name, scope:, href:, method:)
        (@affordance_definitions ||= []) << { name: name, scope: scope, href: href, method: method }
      end

      def link_definitions        = @link_definitions        || []
      def affordance_definitions  = @affordance_definitions  || []
    end

    # ── Call ───────────────────────────────────────────────────────────────────

    # Accepts an optional context keyword so the signature is backward-compatible
    # with `serializer.call(resource)` callers (existing wrapper POROs).
    def call(resource, context: nil)
      options = build_serializer_options
      hash    = self.class.serializer.new(resource, options).serializable_hash

      inject_hateoas!(hash, resource, context) if context

      hash.to_json
    end

    private

    def build_serializer_options
      graph = self.class.combine_graph
      graph.empty? ? {} : { include: graph.map(&:to_sym) }
    end

    # Injects links into every data item and permitted affordances into meta.
    def inject_hateoas!(hash, resource, context)
      items = Array(resource)

      if hash[:data].is_a?(Array)
        items.each_with_index { |item, i| inject_item_links!(hash[:data][i], item, context) }
      else
        inject_item_links!(hash[:data], resource, context)
      end

      actions = permitted_affordances(context)
      unless actions.empty?
        hash[:meta] ||= {}
        hash[:meta][:actions] = actions
      end
    end

    def inject_item_links!(data_node, item, context)
      return unless data_node

      computed = self.class.link_definitions.each_with_object({}) do |defn, acc|
        acc[defn[:name]] = defn[:block].call(item, context)
      end
      data_node[:links] = (data_node[:links] || {}).merge(computed) unless computed.empty?
    end

    def permitted_affordances(context)
      self.class.affordance_definitions.each_with_object([]) do |defn, arr|
        resource_name, action_name = defn[:scope].split(":", 2)
        next unless context.allowed?(resource_name, action_name&.to_sym || :read)

        arr << {
          name:   defn[:name],
          href:   context.url(defn[:href]),
          method: defn[:method]
        }
      end
    end
  end
end
