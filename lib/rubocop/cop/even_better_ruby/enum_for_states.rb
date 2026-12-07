# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # Back a model's state with an `enum`, not a list constant checked by an inclusion validation.
      # An enum gives predicates (`quote.linked?`), bang methods (`quote.linked!`) and scopes
      # (`Quote.linked`) for free.
      #
      # Checks constants named `STATES`, `STATUSES` or ending in `_STATES`/`_STATUSES` that hold a
      # list of strings or symbols, in a model (a class under `app/models/` or inheriting from
      # `ApplicationRecord`/`ActiveRecord::Base`), when an inclusion validation uses the constant
      # (`validates :state, inclusion: {in: STATES}`, `validates_inclusion_of :state, in: STATES`)
      # and the class has no `enum` for that attribute. Subset constants used elsewhere (scopes,
      # checks) are fine.
      #
      # New lists must be enums; adding a value to an existing list is fine. The offense is reported
      # on the constant's first line only, so in diff mode adding an element on a later line of a
      # multi-line list is not reported. Limitation: for a one-line list (`STATES = %w[a b]`),
      # adding a value changes the reported line.
      #
      # @example
      #   # bad
      #   class Quote < ApplicationRecord
      #     STATES = %w[quoted superseded linked].freeze
      #
      #     validates :state, inclusion: {in: STATES}
      #   end
      #
      #   # good
      #   class Quote < ApplicationRecord
      #     enum :state, {quoted: "quoted", superseded: "superseded", linked: "linked"}
      #   end
      class EnumForStates < Base
        MSG = "Use `enum :%<attribute>s, {...}` instead of `%<constant>s` with an inclusion validation: " \
              "it gives predicates, bang methods and scopes."
        NAME = /\A(?:\w+_)?(?:STATES|STATUSES)\z/

        def_node_matcher :literal_list?, "{(array {str sym dstr}+) (send (array {str sym dstr}+) :freeze)}"
        def_node_matcher :model_superclass?, "(const {nil? cbase (const {nil? cbase} :ActiveRecord)} {:ApplicationRecord :Base})"
        def_node_matcher :validates, "(send nil? :validates $(sym _) ... (hash <(pair (sym :inclusion) $_) ...>))"
        def_node_matcher :validates_inclusion_of, "(send nil? :validates_inclusion_of $(sym _) ... (hash <(pair (sym :in) $_) ...>))"
        def_node_matcher :in_option, "(hash <(pair (sym :in) $_) ...>)"

        def on_casgn(node)
          _scope, name, value = *node
          return unless NAME.match?(name.to_s) && value && literal_list?(value)

          klass = node.each_ancestor(:class).first
          return unless klass && model?(klass)

          attribute = validated_attribute(klass, name)
          return if attribute.nil? || enum?(klass, attribute)

          add_offense(node.loc.name, message: format(MSG, attribute: attribute, constant: name))
        end

        private

        def model?(klass)
          model_superclass?(klass.parent_class) || processed_source.file_path.to_s.include?("/app/models/")
        end

        def validated_attribute(klass, constant)
          klass.each_descendant(:send) do |send|
            attributes, list = inclusion(send)
            return attributes.value if list&.const_type? && list.short_name == constant && list.namespace.nil?
          end
          nil
        end

        def inclusion(send)
          validates(send) { |attribute, option| return [attribute, in_option(option) || option] }
          validates_inclusion_of(send) { |attribute, list| return [attribute, list] }
          nil
        end

        def enum?(klass, attribute)
          klass.each_descendant(:send).any? do |send|
            next false unless send.receiver.nil? && send.method?(:enum)

            first = send.first_argument
            if first&.sym_type?
              first.value == attribute
            else
              first&.hash_type? && first.keys.any? { |key| key.sym_type? && key.value == attribute }
            end
          end
        end
      end
    end
  end
end
