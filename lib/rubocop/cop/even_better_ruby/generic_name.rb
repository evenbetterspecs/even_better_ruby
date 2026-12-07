# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # Generic names (`row`, `obj`, `data`...) hide what a value is. Name local variables, instance
      # variables, method and block parameters after what they hold. Block parameters over CSV or
      # spreadsheet rows (the iterated receiver mentions csv, sheet, rows or table) are left alone,
      # since there `row` is the right name.
      #
      # @example
      #   # bad
      #   row = BuyerInsuranceFulfillment.find_by(id: fulfillment_id)
      #   purchase.buyer_insurance_fulfillments.find_each { |row| row.void! }
      #
      #   # good
      #   fulfillment = BuyerInsuranceFulfillment.find_by(id: fulfillment_id)
      #   purchase.buyer_insurance_fulfillments.find_each { |fulfillment| fulfillment.void! }
      #   CSV.foreach(path, headers: true) { |row| import(row) }
      class GenericName < Base
        MSG = "Name `%<name>s` after what it holds."
        MSG_EXAMPLE = "Name `%<name>s` after what it holds (e.g. `%<example>s`)."
        FINDERS = %i[
          find find_by find_by! new create create! build first first! last last! take take! sole find_sole_by
          find_or_create_by find_or_create_by! find_or_initialize_by create_or_find_by
        ].freeze
        TABULAR = /csv|sheet|rows|table|xls|select_all|exec_query/i
        # Rails validator signatures, where `record` is the convention.
        VALIDATORS = %i[validate validate_each validates_each].freeze

        def on_lvasgn(node)
          check(node, node.name, node.expression && record_name(node.expression))
        end
        alias on_ivasgn on_lvasgn

        def on_arg(node)
          owner = node.each_ancestor(:args).first&.parent
          return if owner && VALIDATORS.include?(owner.method_name)
          # `def parse_row(row)`: the method name already says what the parameter is.
          return if owner&.any_def_type? && owner.method_name.to_s.include?(node.name.to_s)
          return check(node, node.name) unless owner&.any_block_type?
          return if owner.send_node.source.match?(TABULAR) || memo?(owner, node)

          element = element_name(owner.send_node.receiver)
          # `records.each { |record| }`: the name follows the collection's.
          return if element == node.name.to_s

          # With `|key, value|` the first parameter is not the element: no example.
          single = owner.arguments.one? || %i[each_with_index each_with_object].include?(owner.method_name)
          check(node, node.name, (element if single && owner.arguments.first.equal?(node)))
        end
        alias on_optarg on_arg
        alias on_kwarg on_arg
        alias on_kwoptarg on_arg

        private

        def check(node, name, example = nil)
          name = name.to_s.delete("@")
          return unless cop_config.fetch("ForbiddenNames", []).include?(name)

          message = example && example != name ? MSG_EXAMPLE : MSG
          add_offense(node.loc.name || node, message: format(message, name: name, example: example))
        end

        # `BuyerInsuranceFulfillment.find_by(...)`, `.where(...).first` -> `buyer_insurance_fulfillment`;
        # `shipment.transaction_records.new(...)` -> `transaction_record`.
        def record_name(value)
          return unless value.call_type? && FINDERS.include?(value.method_name)

          receiver = value
          while receiver&.call_type? && !association?(receiver.receiver)
            receiver = receiver.receiver
            # `Builder.new(...).build`: the value comes from an instance, not a finder.
            return if receiver&.call_type? && FINDERS.include?(receiver.method_name)
          end
          return element_name(receiver.receiver) if receiver&.call_type?
          return unless receiver&.const_type?

          receiver.short_name.to_s.gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
        end

        # The accumulator of `each_with_object` (last) and `inject`/`reduce` (first).
        def memo?(block, node)
          args = block.arguments.to_a
          case block.method_name
          when :each_with_object then args.last.equal?(node)
          when :inject, :reduce then args.first.equal?(node)
          else false
          end
        end

        def association?(node)
          node&.call_type? && node.receiver && !node.arguments? && element_name(node)
        end

        # `purchase.buyer_insurance_fulfillments.find_each { |x| }` -> `buyer_insurance_fulfillment`.
        def element_name(receiver)
          name = case receiver&.type
                 when :send, :csend then receiver.method_name.to_s unless receiver.arguments?
                 when :lvar, :ivar then receiver.children.first.to_s.delete("@")
                 end
          return unless name&.match?(/[^s]s\z/) && !name.start_with?("get_", "to_") && !%w[values keys].include?(name)

          # shortcut: naive singular (no ActiveSupport dependency); irregular plurals get a wrong example.
          name.sub(/ies\z/, "y").sub(/(ss|x|ch|sh)es\z/, '\\1').sub(/([^s])s\z/, '\\1')
        end
      end
    end
  end
end
