# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # Every route has a name, so code links to it with a helper (`shipment_label_path`) instead of
      # a hand-built string. Rails names `resources`, `root` and verb routes with a static path
      # (`get "exit", to: "sessions#destroy"` is `exit_path`), but not a path with a segment such as
      # `:id`: those need `as:`. Redirects are left alone.
      #
      # @example
      #   # bad
      #   get "shipments/:id/label" => "labels#show"
      #   get "shipments/:id/label", to: "labels#show"
      #
      #   # good
      #   get "shipments/:id/label" => "labels#show", as: :shipment_label
      #   get "exit", to: "sessions#destroy"
      #   resources :shipments do
      #     resource :label, only: :show
      #   end
      class NamedRoute < Base
        MSG = "Name the route with `as:` so code can use its helper instead of building the path."
        VERBS = Set[:get, :post, :put, :patch, :delete, :match].freeze
        # Rails derives a name from a path made only of these characters.
        STATIC_PATH = %r{\A[\w\-/]+\z}

        def_node_matcher :redirect?, "(send nil? :redirect ...)"

        def on_send(node)
          return unless node.receiver.nil? && VERBS.include?(node.method_name)

          path, target = path_and_target(node)
          return if path.nil? || STATIC_PATH.match?(path.delete_suffix("(.:format)"))
          return if named?(node) || (target && redirect?(target))

          add_offense(node)
        end

        private

        # `get "path", to: "c#a"` or the shorthand `get "path" => "c#a"`; nil for `get :action`.
        def path_and_target(node)
          first = node.first_argument
          return [first.value, option(node, :to)] if first&.str_type?
          return unless first&.hash_type?

          shorthand = first.pairs.first
          [shorthand.key.value, shorthand.value] if shorthand&.key&.str_type?
        end

        def named?(node)
          as = option(node, :as)
          as && !as.nil_type? && !as.false_type?
        end

        def option(node, key)
          options = node.last_argument
          return unless options&.hash_type?

          options.pairs.find { |pair| pair.key.sym_type? && pair.key.value == key }&.value
        end
      end
    end
  end
end
