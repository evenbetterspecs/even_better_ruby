# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # Don't dig into another object's serialized data (a JSON or hash attribute) from outside its
      # class: ask the object, and let its class own the keys. The attributes are those whose name
      # matches one of the `DataAttributes` patterns; receivers named in `AllowedReceivers` are
      # plain hashes or API responses, not objects that own the data.
      #
      # @example
      #   # bad
      #   shipment.shopify_order_data&.dig("shopify_order_id")
      #   row.update!(metadata: row.metadata.merge("voided_at" => Time.current))
      #
      #   # good
      #   shipment.shopify_order_id
      #
      #   class Shipment < ApplicationRecord
      #     def shopify_order_id
      #       shopify_order_data&.dig("shopify_order_id")
      #     end
      #   end
      class ReachIntoData < Base
        MSG = "Ask `%<owner>s` for it: add a method on its class (e.g. `%<owner>s.%<key>s`) " \
              "instead of digging into `%<attribute>s`."
        RESTRICT_ON_SEND = %i[dig [] []= fetch merge merge!].freeze

        def_node_matcher :attribute_call, "(call $!{nil? self} $_)"
        def_node_matcher :try_call, "(call $!{nil? self} {:try :try!} (sym $_))"
        def_node_matcher :key, "{(call _ _ ({sym str} $_) ...) (call _ _ (hash (pair ({sym str} $_) _) ...))}"

        def on_send(node)
          owner, attribute = attribute_call(node.receiver) || try_call(node.receiver) if node.receiver
          return unless owner && data_attribute?(attribute)

          name = owner_name(owner)
          return if name.nil? || cop_config.fetch("AllowedReceivers", []).include?(name)

          method = key(node)&.to_s&.gsub(/([a-z\d])([A-Z])/, '\1_\2')&.downcase&.tr("- ", "__") || "..."
          add_offense(node, message: format(MSG, owner: name, key: method, attribute: attribute))
        end
        alias on_csend on_send

        private

        def data_attribute?(attribute)
          cop_config.fetch("DataAttributes", []).any? { |pattern| attribute.to_s.match?(Regexp.new(pattern)) }
        end

        def owner_name(owner)
          owner = owner.receiver while owner.call_type? && owner.method_name == :reload && owner.receiver
          case owner.type
          when :lvar, :ivar, :cvar then owner.children.first.to_s.delete("@")
          when :send, :csend then owner.method_name.to_s
          end
        end
      end
    end
  end
end
