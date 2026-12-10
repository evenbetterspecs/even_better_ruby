# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # Ask the object instead of comparing one of its attributes to a literal.
      #
      # Only attributes that hold a state or a name are checked, so comparisons of request data,
      # `ENV`, hashes (`row["state"]`), `to_s` and numbers are left alone:
      #
      # - `StateAttributes` (`state`, `status`) and names ending in `StateSuffixes` (`_state`,
      #   `_status`), with or without a receiver. The predicate goes on the receiver, as a Rails
      #   `enum` gives it (`quote.linked?`; `prefix: true` would make it `claim_state_not_started?`).
      # - `NameAttributes` (`name`, `type`, `kind`, `provider`), only with an explicit
      #   receiver: the predicate goes on the object the name belongs to (`platform.shopify?`).
      #   `code` is left out: it is mostly HTTP codes. An STI `type == "Shipments::External"` is skipped.
      # - `<assoc>_id == Const.meth.id`: ask the association (`store.platform.shopify?`).
      # - A state checked against a SCREAMING_CASE list constant, with `in?` or `include?`
      #   (`shipment.label_state.in?(Shipment::GENERATED_LABEL_STATES)` → `shipment.label_generated?`).
      #   The predicate is the attribute without `_state`/`_status`, then the constant without the
      #   attribute's words and its `_STATES`/`_STATUSES` suffix. Literal arrays are not checked.
      #
      # The literal is a string, a symbol or a SCREAMING_CASE constant; it becomes the predicate
      # name (`"refund pending"` → `refund_pending?`, `Fulfillment::CANCELLED_NO_CHARGE` →
      # `cancelled_no_charge?`). Literals that do not make a method name (`"200"`) are skipped,
      # and so are ALL_CAPS strings (`"IN_PROGRESS"`, API data) and a comparison that is the whole body
      # of a `def x?` (the predicate itself). Receivers that cannot have the predicate are skipped:
      # constants (`Klass.name`), `x.class`, calls with arguments (`hash[key]`, `aasm(:fraud)`) and
      # `AllowedReceivers` (regexps on the receiver source; default: Stripe objects).
      # No autocorrect: the receiver may not have the predicate yet.
      #
      # @example
      #   # bad
      #   quote.state == "linked"
      #   quote&.state != "superseded"
      #   store.platform.name == "Shopify"
      #   store.platform_id == Platform.shopify.id
      #   shipment.label_state.in?(Shipment::GENERATED_LABEL_STATES)
      #   Shipment::PENDING_LABEL_STATES.include?(shipment.label_state)
      #
      #   # good
      #   quote.linked?
      #   !quote&.superseded?
      #   store.platform.shopify?
      #   shipment.label_generated?
      #   shipment.label_pending?
      #
      #   def linked? = state == "linked"
      #   def label_generated? = label_state.in?(GENERATED_LABEL_STATES)
      class PredicateOverLiteralComparison < Base
        MSG = "Ask the object: `%<predicate>s` (an enum gives it for free), not `%<source>s`."
        MSG_LIST = "Ask the object: `%<predicate>s` (add it to the model once if it is missing), not `%<source>s`."
        RESTRICT_ON_SEND = %i[== != in? include?].freeze
        LIST_SUFFIX = /(\A|_)(states|statuses)\z/
        PREDICATE_NAME = /\A[a-z_][a-z0-9_]*\z/

        def_node_matcher :attribute, "({send csend} $_ $_)"
        def_node_matcher :association_id, "(send (send const $_) :id)"
        def_node_matcher :screaming_const, "(const _ $_)"

        def on_send(node)
          return if predicate_body?(node)

          if node.method?(:in?) || node.method?(:include?)
            predicate = membership_suggestion(node)
            message = MSG_LIST
          else
            predicate = comparison_suggestion(node)
            message = MSG
          end
          return unless predicate

          add_offense(node, message: format(message, predicate: predicate, source: node.source))
        end
        alias on_csend on_send

        private

        def comparison_suggestion(node)
          left = node.receiver
          right = node.first_argument
          return unless left && right

          predicate = suggestion(left, right) || suggestion(right, left)
          predicate && node.method?(:!=) ? "!#{predicate}" : predicate
        end

        # `shipment.label_state.in?(Shipment::GENERATED_LABEL_STATES)` and
        # `Shipment::GENERATED_LABEL_STATES.include?(shipment.label_state)` → `shipment.label_generated?`
        def membership_suggestion(node)
          return unless node.arguments.one?

          attribute_node, list = node.method?(:in?) ? [node.receiver, node.first_argument] : [node.first_argument, node.receiver]
          constant = list && screaming_const(list)&.to_s
          return unless constant && constant == constant.upcase

          attribute(attribute_node) do |receiver, method|
            next if data?(receiver) || !state_attribute?(method)

            name = list_predicate_name(method, constant)
            next unless name

            dot = attribute_node.csend_type? ? "&." : "."
            implicit?(receiver) ? "#{name}?" : "#{receiver.source}#{dot}#{name}?"
          end
        end

        # `label_state` + `GENERATED_LABEL_STATES` → `label_generated`; `state` + `FINAL_STATES` → `final`.
        def list_predicate_name(method, constant)
          stem = method.to_s.sub(/_?(state|status)\z/, "").split("_")
          rest = constant.downcase.sub(LIST_SUFFIX, "").split("_") - stem
          return if rest.empty?

          name = (stem + rest).join("_")
          name if PREDICATE_NAME.match?(name)
        end

        def suggestion(attribute_node, literal_node)
          return association_suggestion(attribute_node, literal_node) if association_id(literal_node)

          name = predicate_name(literal_node)
          return unless name

          attribute(attribute_node) do |receiver, method|
            next unless checked?(receiver, method)
            # `type == "Shipments::External"` is an STI class: that is `is_a?`, not a predicate.
            next if method == :type && literal_node.str_type? && literal_node.value.match?(/\A[A-Z]/)

            dot = attribute_node.csend_type? ? "&." : "."
            implicit?(receiver) ? "#{name}?" : "#{receiver.source}#{dot}#{name}?"
          end
        end

        # `store.platform_id == Platform.shopify.id` → `store.platform.shopify?`
        def association_suggestion(attribute_node, literal_node)
          association_id(literal_node) do |name|
            next unless PREDICATE_NAME.match?(name.to_s)

            attribute(attribute_node) do |receiver, method|
              next unless method.end_with?("_id")

              association = method.to_s.delete_suffix("_id")
              dot = attribute_node.csend_type? ? "&." : "."
              prefix = implicit?(receiver) ? "" : "#{receiver.source}#{dot}"
              "#{prefix}#{association}#{dot}#{name}?"
            end
          end
        end

        def checked?(receiver, method)
          return false if data?(receiver)
          return true if state_attribute?(method)

          !implicit?(receiver) && cop_config.fetch("NameAttributes", []).include?(method.to_s)
        end

        def state_attribute?(method)
          cop_config.fetch("StateAttributes", []).include?(method.to_s) ||
            cop_config.fetch("StateSuffixes", []).any? { |suffix| method.end_with?(suffix) }
        end

        def predicate_name(node)
          value =
            case node.type
            when :str, :sym then node.value.to_s
            when :const then screaming_const(node).to_s
            end
          return unless value
          # Constants must be SCREAMING_CASE (not a class); strings must not be: "IN_PROGRESS" is API data.
          return if node.const_type? ^ (value == value.upcase)

          name = value.downcase.gsub(/[^a-z0-9]+/, "_").gsub(/\A_+|_+\z/, "")
          name if PREDICATE_NAME.match?(name)
        end

        # `Klass.name`, `x.class.name`, `hash[key].type`, `aasm(:fraud).from_state` and API objects
        # (`AllowedReceivers`) do not have the predicates.
        def data?(receiver)
          return false if receiver.nil?

          receiver.const_type? || (receiver.call_type? && (receiver.method?(:class) || receiver.arguments?)) ||
            cop_config.fetch("AllowedReceivers", []).any? { |pattern| Regexp.new(pattern).match?(receiver.source) }
        end

        def implicit?(receiver)
          receiver.nil? || receiver.self_type?
        end

        def predicate_body?(node)
          node.parent&.def_type? && node.parent.method_name.end_with?("?") && node.parent.body.equal?(node)
        end
      end
    end
  end
end
