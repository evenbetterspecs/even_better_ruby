# frozen_string_literal: true

require "pathname"

module RuboCop
  module Cop
    module EvenBetterRuby
      # With `--diff`: a snake_case string (a status, an event, a variant...) added in more than one
      # changed file is a domain value that should live in one constant. Keys are left alone (hash
      # keys, `[]`, `dig`, `fetch`, `slice`... arguments, `ENV` and `params` keys, i18n keys), and so
      # are constant values. Does nothing with `--all`.
      #
      # @example
      #   # bad: in a job and in a mailer of the same change
      #   Emails::CancelledWorker.perform_async(shipment.id, "shopify_order_cancelled")
      #   return if variant == "shopify_order_cancelled"
      #
      #   # good
      #   Emails::CancelledWorker.perform_async(shipment.id, Emails::CancelledWorker::SHOPIFY_ORDER_CANCELLED)
      #   return if variant == SHOPIFY_ORDER_CANCELLED
      class DuplicateDomainLiteral < Base
        MSG = "`%<literal>s` is also added in %<files>s: define it once in a constant."
        SNAKE_CASE = /\A[a-z][a-z0-9]*(?:_[a-z0-9]+)+\z/

        def_node_matcher :key_lookup?, <<~PATTERN
          {
            (send {nil? (const {nil? cbase} :I18n)} {:t :translate :l :localize} ...)
            (call _ {:[] :[]= :dig :fetch :key? :slice :except :delete :require :permit} ...)
          }
        PATTERN

        def on_str(node)
          return unless ::EvenBetterRuby::Diff.changed_lines && domain_literal?(node)
          return unless ::EvenBetterRuby::Diff.changed?(processed_source.file_path, node.first_line)

          others = ::EvenBetterRuby::Diff.literal_files.fetch(node.value, []) - [File.realpath(processed_source.file_path)]
          return if others.empty?

          add_offense(node, message: format(MSG, literal: node.source, files: others.map { |file| relative(file) }.join(", ")))
        end

        private

        def domain_literal?(node)
          return false unless node.value.length >= cop_config["MinLength"] && SNAKE_CASE.match?(node.value)
          return false if node.parent&.pair_type? && node.parent.key.equal?(node)
          return false if node.parent&.call_type? && key_lookup?(node.parent)

          node.each_ancestor(:casgn).none?
        end

        def relative(file)
          Pathname.new(file).relative_path_from(File.realpath(Dir.pwd)).to_s
        end
      end
    end
  end
end
