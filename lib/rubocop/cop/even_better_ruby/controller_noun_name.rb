# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # A controller is named after the resource it serves (a noun), not after what it does (a verb).
      # Only the first word of the name is checked, against the configurable `Verbs` map
      # (verb => the noun to name the resource after); a leading `Bulk` is skipped. Plurals such as
      # `ExportsController` are nouns and are not flagged.
      #
      # @example
      #   # bad
      #   class SyncProductVariantsController < ApplicationController
      #   end
      #
      #   class CalculateRatesController < ApplicationController
      #   end
      #
      #   # good
      #   class ProductVariantSyncsController < ApplicationController
      #   end
      #
      #   class RateCalculationsController < ApplicationController
      #   end
      class ControllerNounName < Base
        MSG = "Name the controller after a resource (a noun), not the verb `%<verb>s`, e.g. `%<example>s`."

        def on_class(node)
          name = node.identifier.short_name.to_s
          return unless name.end_with?("Controller")

          words = name.delete_suffix("Controller").scan(/[A-Z][a-z\d]*/).map(&:downcase)
          words.shift if words.first == "bulk" && words.size > 1
          verb, *object = words
          noun = cop_config.fetch("Verbs", {})[verb]
          return unless noun

          add_offense(node.identifier, message: format(MSG, verb: verb, example: example(object, noun)))
        end

        private

        # SyncProductVariants -> ProductVariantSyncs, CalculateRates -> RateCalculations.
        def example(object, noun)
          words = object.dup
          words[-1] = words[-1].sub(/ies\z/, "y").sub(/(?<![su])s\z/, "") if words.any?
          "#{(words + [pluralize(noun)]).map(&:capitalize).join}Controller"
        end

        def pluralize(word)
          return "#{word}es" if word.match?(/(s|sh|ch|x)\z/)
          return word.sub(/y\z/, "ies") if word.match?(/[^aeiou]y\z/)

          "#{word}s"
        end
      end
    end
  end
end
