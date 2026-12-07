# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # A class or module already longer than `Max` lines of code should not keep growing: put the
      # new behaviour in a new class. `Metrics/ClassLength` with a message that says what to do, and
      # it also checks modules. With `--diff` it is reported when any line inside the class changed.
      #
      # @example Max: 200
      #   # bad: adding a method to a 240-line service
      #   class BuildShipmentsService
      #     # ... 240 lines ...
      #     def cart_insurance_data(order)
      #     end
      #   end
      #
      #   # good
      #   class BuildShipmentsService
      #     # ... 240 lines ...
      #   end
      #
      #   class CartInsuranceData
      #     def call
      #     end
      #   end
      class GrowingLargeFile < Metrics::ClassLength
        MSG = "This %<label>s has %<length>d lines: put the new behaviour in a new class."

        def on_module(node)
          check_code_length(node)
        end

        private

        def message(length, _max_length)
          format(MSG, label: cop_label.downcase, length: length)
        end
      end
    end
  end
end
