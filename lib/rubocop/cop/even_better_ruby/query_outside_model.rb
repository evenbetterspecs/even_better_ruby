# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # A query that encodes a business rule belongs on the model as a named scope. A query that only
      # looks records up by values from input stays where it is.
      #
      # Outside `AllowedPaths` (models, query objects, finders, db), flags `where`, `where.not`, `rewhere`,
      # `find_by`, `find_by!`, `exists?` and `find_or_*_by` when:
      #
      # - a condition has a fixed value: a literal (string, symbol, number, `true`/`false`/`nil`),
      #   a constant, an array of those, or a range with a literal/constant end. This includes magic
      #   ids (`status_message_id: 12`) and natural keys (`umbrella_name: "USPS"`): a scope names them.
      #   A literal on a `PersonalDataColumns` column is reported as personal data in code;
      # - the condition is an SQL string, unless it is only `column op ?` comparisons (joined by
      #   AND/OR) whose binds all come from input;
      # - one chain has more than `MaxChain` `where`/`joins`/`left_joins`/`merge`/`or` steps
      #   (reported as info: extract a scope or a query object).
      #
      # @example
      #   # bad
      #   Report.where(state: "fetching")
      #   stores.where(is_active: false)
      #   Company.where.not(hubspot_company_id: nil)
      #   shipments.find_by(last_status_message_id: 12)
      #   CourierAccount.where(umbrella_name: "USPS", company_id: company.id)
      #   stores.where("infos->>'shopify_bfs' = ?", "true")
      #
      #   # good
      #   Report.fetching
      #   stores.inactive
      #   Company.synced_to_hubspot
      #   shipments.in_transit.first
      #   CourierAccount.usps.where(company_id: company.id)
      #   stores.shopify_bfs
      #   User.find_by(id: user_id)
      #   stores.where(company_id: params[:company_id])
      #   shipments.where("shipments.updated_at >= ?", params[:from])
      class QueryOutsideModel < Base
        MSG = "`%<condition>s` is a rule, not a lookup: name it as a scope on the model%<example>s."
        PERSONAL_MSG = "Personal data does not belong in code: `%<condition>s`."
        SQL_MSG = "SQL belongs in a scope on the model: name this condition."
        CHAIN_MSG = "%<count>d query steps in one chain: extract a scope or a query object."
        RESTRICT_ON_SEND = %i[where not rewhere find_by find_by! exists? find_or_create_by find_or_create_by!
                              find_or_initialize_by].freeze
        CHAIN_METHODS = %i[where not rewhere joins left_joins left_outer_joins merge or].freeze
        LITERALS = %i[str sym int float rational true false nil].freeze
        PLAIN_COMPARISON = /\A\s*[\w."]+\s*(?:=|<>|!=|<=|>=|<|>|IN|NOT IN|LIKE|ILIKE)\s*(?:\(\s*\?\s*\)|\?|\(\s*:\w+\s*\)|:\w+)\s*\z/i

        def on_new_investigation
          path = processed_source.file_path.to_s
          @allowed_path = cop_config.fetch("AllowedPaths", []).any? { |dir| path.include?("/#{dir}/") || path.start_with?("#{dir}/") }
        end

        def on_send(node)
          return if @allowed_path
          return if node.method_name == :not && !where_receiver?(node)

          check_conditions(node)
          check_chain(node)
        end
        alias on_csend on_send

        private

        def where_receiver?(node)
          node.receiver&.call_type? && node.receiver.method?(:where)
        end

        def check_conditions(node)
          first = node.first_argument
          return unless first

          if first.type?(:str, :dstr)
            add_offense(node.loc.selector.join(node.source_range.end), message: SQL_MSG) unless plain_comparison?(node)
          elsif first.hash_type?
            pair = fixed_pair(first)
            report_pair(node, pair) if pair
          end
        end

        def plain_comparison?(node)
          sql, *binds = node.arguments
          return false unless sql.str_type?
          return false unless sql.value.split(/\s+(?:AND|OR)\s+/i).all? { |part| part.match?(PLAIN_COMPARISON) }

          binds.all? do |bind|
            bind.hash_type? ? bind.pairs.none? { |pair| fixed?(pair.value) } : !fixed?(bind)
          end
        end

        # The first `key => value` pair (nested hashes included) whose value is fixed.
        def fixed_pair(hash)
          hash.pairs.each do |pair|
            return pair if fixed?(pair.value)
            next unless pair.value.hash_type?

            nested = fixed_pair(pair.value)
            return nested if nested
          end
          nil
        end

        def fixed?(node)
          return false unless node

          case node.type
          when *LITERALS, :const then true
          when :array then node.children.any? && node.children.all? { |child| fixed?(child) }
          when :irange, :erange then node.children.compact.any? && node.children.compact.all? { |child| fixed?(child) }
          when :begin then node.children.one? && fixed?(node.children.first)
          else false
          end
        end

        def report_pair(node, pair)
          column = pair.key.type?(:sym, :str) ? pair.key.value.to_s.split(".").last : nil
          if column && personal_data?(column) && !pair.value.const_type?
            add_offense(pair, message: format(PERSONAL_MSG, condition: pair.source))
          else
            add_offense(pair, message: format(MSG, condition: pair.source, example: example(column, pair.value)))
          end
        end

        def personal_data?(column)
          cop_config.fetch("PersonalDataColumns", []).any? { |name| column == name || column.start_with?("#{name}_") }
        end

        # A scope name for the simple cases: `state: "fetching"` → `.fetching`, `is_active: true` → `.active`.
        def example(column, value)
          name =
            case value.type
            when :str, :sym then value.value.to_s
            when :true then column&.delete_prefix("is_")
            when :false then "not_#{column&.delete_prefix("is_")}"
            end
          name = name&.downcase&.gsub(/[^a-z0-9]+/, "_")&.gsub(/\A_+|_+\z/, "")
          name&.match?(/\A[a-z_][a-z0-9_]*\z/) ? " (e.g. `.#{name}`)" : ""
        end

        def check_chain(node)
          return if chain_continues?(node)

          count = 0
          link = node
          while link&.call_type?
            count += 1 if CHAIN_METHODS.include?(link.method_name) && !link.method?(:not) # where.not is one step
            link = link.receiver
          end
          return unless count > cop_config.fetch("MaxChain", 2)

          add_offense(node.loc.selector, message: format(CHAIN_MSG, count: count), severity: :info)
        end

        # Only the outermost query of a chain reports it, so a chain is reported once.
        def chain_continues?(node)
          parent = node.parent
          parent = parent.parent while parent&.begin_type?
          return false unless parent&.call_type? && parent.receiver.equal?(node)

          CHAIN_METHODS.include?(parent.method_name) || RESTRICT_ON_SEND.include?(parent.method_name) ||
            chain_continues_through?(parent)
        end

        # `where(...).order(...).where(...)`: a non-query link between two queries keeps the chain going.
        def chain_continues_through?(node)
          link = node.parent
          while link&.call_type? && link.receiver.equal?(node)
            return true if CHAIN_METHODS.include?(link.method_name)

            node = link
            link = link.parent
          end
          false
        end
      end
    end
  end
end
