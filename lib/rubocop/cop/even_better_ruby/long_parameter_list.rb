# frozen_string_literal: true

module RuboCop
  module Cop
    module EvenBetterRuby
      # A method with more than `MaxPositional` positional parameters is easy to call with the
      # arguments in the wrong order: use keyword arguments or pass an object. Keyword parameters do
      # not count. A background job's `perform` (under app/jobs or app/workers, or in a class that
      # includes `Sidekiq::Job`/`Sidekiq::Worker` or inherits `ApplicationJob`/`ActiveJob::Base`) has
      # serialized, positional arguments: more than `MaxJobArguments` means it should receive a
      # record's id and load the rest itself.
      #
      # @example MaxPositional: 3, MaxJobArguments: 4
      #   # bad
      #   def charge(shipment, amount, currency, reason)
      #   end
      #
      #   def perform(shipment_id, variant, order_number, buyer_amount, buyer_currency)
      #   end
      #
      #   # good
      #   def charge(shipment, amount:, currency:, reason:)
      #   end
      #
      #   def perform(shipment_id, variant)
      #     shipment = Shipment.find(shipment_id)
      #   end
      class LongParameterList < Base
        MSG = "%<count>d positional parameters: use keyword arguments or pass an object."
        MSG_JOB = "This job takes %<count>d arguments: pass the record's id and load the rest in the job."
        JOB_PATH = %r{/app/(jobs|workers)/}

        def_node_matcher :job_class?, <<~PATTERN
          {
            (class _ (const {nil? cbase} :ApplicationJob) _)
            (class _ (const (const {nil? cbase} :ActiveJob) :Base) _)
            (class _ _ `(send nil? :include (const (const {nil? cbase} :Sidekiq) {:Job :Worker})))
          }
        PATTERN

        def on_def(node)
          count = node.arguments.count { |argument| argument.type?(:arg, :optarg, :mlhs) }
          if job_perform?(node)
            add_offense(node.arguments, message: format(MSG_JOB, count: count)) if count > cop_config["MaxJobArguments"]
          elsif count > cop_config["MaxPositional"]
            add_offense(node.arguments, message: format(MSG, count: count))
          end
        end
        alias on_defs on_def

        private

        def job_perform?(node)
          node.method?(:perform) &&
            (processed_source.file_path.match?(JOB_PATH) || node.each_ancestor(:class).any? { |klass| job_class?(klass) })
        end
      end
    end
  end
end
