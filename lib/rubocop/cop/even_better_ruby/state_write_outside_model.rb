# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # Change another object's state through an intention-revealing method on its model, not
      # field by field from outside.
      #
      # Flags `update!`, `update`, `update_columns`, `update_column` and `update_attribute` on an
      # explicit receiver (not `self`) that:
      #
      # - set a state attribute (`StateAttributes`, or a name ending in `StateSuffixes`) to a
      #   string, symbol or SCREAMING_CASE constant: use the enum's bang method (`row.refund_pending!`)
      #   or a model method named after why the state changes;
      # - with `FlagWrites` (default true), set one attribute, alone, to `true`, `false` or the
      #   current time (`Time.current`, `Time.now`, `Time.zone.now`, `DateTime.now`, `Date.today`,
      #   `Date.current`): a flag or a timestamp is still a change with a reason to name.
      #
      # Writes on `self` or an implicit receiver (inside the model) and writes of variables or
      # params are not flagged.
      #
      # @example
      #   # bad
      #   row.update!(state: "refund_pending")
      #   row.update!(state: "refund_pending", cancellation_source: SOURCE, last_error: nil)
      #   locked_store.update!(cart_access_enabled: false)
      #   row.update!(last_attempted_at: Time.current)
      #
      #   # good
      #   row.refund_pending!
      #   row.reopen_for_refund!
      #   locked_store.disable_cart_access!
      #   row.record_attempt!
      #
      #   # good (inside the model)
      #   def reopen_for_refund!
      #     update!(state: "refund_pending", last_error: nil)
      #   end
      class StateWriteOutsideModel < Base
        MSG = "Change `%<receiver>s`'s %<attribute>s through its model: %<suggestion>s, " \
              "not `%<method>s` from outside."
        FLAG_MSG = "Name this change: call a method on `%<receiver>s`'s model named after why " \
                   "`%<attribute>s` changes, not `%<method>s` from outside."
        RESTRICT_ON_SEND = %i[update! update update_columns update_column update_attribute].freeze
        SINGLE_ATTRIBUTE = %i[update_column update_attribute].freeze

        def_node_matcher :current_time?, <<~PATTERN
          {
            (send (const {nil? cbase} :Time) {:current :now})
            (send (send (const {nil? cbase} :Time) :zone) :now)
            (send (const {nil? cbase} :DateTime) {:now :current})
            (send (const {nil? cbase} :Date) {:today :current})
          }
        PATTERN

        def on_send(node)
          receiver = node.receiver
          return if receiver.nil? || receiver.self_type?

          writes = attributes(node)
          return if writes.empty?

          state_write(node, writes) || flag_write(node, writes)
        end
        alias on_csend on_send

        private

        # [[attribute name, value node]] the call writes, or [] when they are not all known.
        def attributes(node)
          if SINGLE_ATTRIBUTE.include?(node.method_name)
            name, value = node.arguments
            return [] unless node.arguments.size == 2 && name.type?(:sym, :str)

            [[name.value.to_s, value]]
          else
            hash = node.first_argument
            return [] unless node.arguments.size == 1 && hash&.hash_type?
            return [] unless hash.pairs.size == hash.children.size && hash.keys.all? { |key| key.type?(:sym, :str) }

            hash.pairs.map { |pair| [pair.key.value.to_s, pair.value] }
          end
        end

        def state_write(node, writes)
          attribute, value = writes.find { |name, value| state_attribute?(name) && literal?(value) }
          return unless attribute

          receiver = node.receiver.source
          suggestion =
            if writes.size == 1 && (bang = bang_name(value))
              "`#{receiver}#{node.loc.dot.source}#{bang}!` (an enum gives it) or a method named after why"
            else
              "a method named after why it changes"
            end
          add_offense(node, message: format(MSG, receiver: receiver, attribute: attribute,
                                                 suggestion: suggestion, method: node.method_name))
        end

        def flag_write(node, writes)
          return unless cop_config.fetch("FlagWrites", true) && writes.size == 1

          attribute, value = writes.first
          return unless value.boolean_type? || current_time?(value)

          add_offense(node, message: format(FLAG_MSG, receiver: node.receiver.source, attribute: attribute,
                                                      method: node.method_name))
        end

        def state_attribute?(name)
          cop_config.fetch("StateAttributes", []).include?(name) ||
            cop_config.fetch("StateSuffixes", []).any? { |suffix| name.end_with?(suffix) }
        end

        def literal?(node)
          node.type?(:str, :sym) || (node.const_type? && node.short_name.to_s == node.short_name.to_s.upcase)
        end

        def bang_name(node)
          value = node.const_type? ? node.short_name.to_s : node.value.to_s
          name = value.downcase.gsub(/[^a-z0-9]+/, "_").gsub(/\A_+|_+\z/, "")
          name if name.match?(/\A[a-z_][a-z0-9_]*\z/)
        end
      end
    end
  end
end
