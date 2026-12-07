# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # Controllers only have the seven RESTful actions. Any other action is a resource of its own,
      # with its own controller. Checks public methods of controllers and the actions routes point to.
      #
      # @example
      #   # bad
      #   class ProductVariantsController < ApplicationController
      #     def sync
      #     end
      #   end
      #
      #   post "product_variants/:id/sync" => "product_variants#sync"
      #
      #   resources :product_variants do
      #     member do
      #       post :sync
      #     end
      #   end
      #
      #   # good
      #   class ProductVariantSyncsController < ApplicationController
      #     def create
      #     end
      #   end
      #
      #   resources :product_variants do
      #     resource :sync, only: :create, controller: "product_variant_syncs"
      #   end
      class RestfulActions < Base
        MSG = "`%<action>s` is not a RESTful action: move it to its own controller with " \
              "`create`/`index`/... (e.g. `ProductVariantSyncsController#create`)."
        ACTIONS = %w[index show new create edit update destroy].freeze
        VERBS = Set[:get, :post, :put, :patch, :delete, :match].freeze
        SCOPES = %i[member collection resource resources].freeze

        def_node_matcher :to_action, <<~PATTERN
          (send nil? VERBS ... (hash <(pair {(sym :to) (str _)} (str $_)) ...>))
        PATTERN
        def_node_matcher :symbol_action, "(send nil? VERBS (sym $_) ...)"
        def_node_matcher :on_option?, <<~PATTERN
          (send nil? VERBS (sym _) ... (hash <(pair (sym :on) (sym {:member :collection})) ...>))
        PATTERN
        def_node_matcher :access_modifier, "(send nil? ${:private :protected :public} $...)"

        def on_class(node)
          return unless node.identifier.short_name.to_s.end_with?("Controller") && node.body

          public_actions(node.body).each do |method|
            add_offense(method.loc.name, message: format(MSG, action: method.method_name))
          end
        end

        def on_send(node)
          action = route_action(node)
          return if action.nil? || allowed?(action)

          add_offense(node, message: format(MSG, action: action))
        end

        private

        def public_actions(body)
          nodes = body.begin_type? ? body.children : [body]
          visibility = :public
          hidden = []
          defs = []
          nodes.each do |child|
            if child.def_type?
              defs << child if visibility == :public
            elsif (modifier, args = access_modifier(child))
              if args.empty?
                visibility = modifier
              elsif modifier != :public
                hidden.concat(args.select(&:sym_type?).map(&:value))
              end
            end
          end
          defs.reject { |method| hidden.include?(method.method_name) || allowed?(method.method_name) }
        end

        def route_action(node)
          if (target = to_action(node))
            return target.split("#", 2).last if target.include?("#")
          elsif (action = symbol_action(node)) && (on_option?(node) || route_scope?(node))
            return action.to_s
          end
          nil
        end

        def route_scope?(node)
          block = node.parent&.begin_type? ? node.parent.parent : node.parent
          block&.block_type? && block.send_node.receiver.nil? && SCOPES.include?(block.method_name)
        end

        def allowed?(action)
          ACTIONS.include?(action.to_s) || cop_config.fetch("AllowedActions", []).include?(action.to_s)
        end
      end
    end
  end
end
