# frozen_string_literal: true

require "pathname"

module RuboCop
  module Cop
    module EvenBetterRuby
      # With `--diff`: a new file under app/ or lib/ comes with its spec. app/services/foo.rb is
      # tested in spec/services/foo_spec.rb, lib/foo.rb in spec/lib/foo_spec.rb (or spec/foo_spec.rb,
      # as in gems), and a controller in a request spec (or a controller spec). Paths are relative to
      # the directory RuboCop runs from. Skips a file whose methods are all private or protected
      # (a concern of helpers, say): its callers' specs cover it. Does nothing with `--all`.
      #
      # @example
      #   # bad: a new app/services/refund_shipment.rb without spec/services/refund_shipment_spec.rb
      #
      #   # good: a new app/services/refund_shipment.rb with spec/services/refund_shipment_spec.rb
      class MissingSpec < Base
        include VisibilityHelp

        MSG = "No spec for this new file: add %<spec>s."

        def on_new_investigation
          path = processed_source.file_path
          return unless processed_source.ast && ::EvenBetterRuby::Diff.changed_lines && ::EvenBetterRuby::Diff.new_file?(path)

          specs = spec_paths(Pathname.new(File.realpath(path)).relative_path_from(File.realpath(Dir.pwd)).to_s)
          return if specs.nil? || specs.any? { |spec| File.exist?(spec) } || only_private_methods?

          add_offense(processed_source.buffer.line_range(1), message: format(MSG, spec: specs.first))
        end

        private

        def only_private_methods?
          defs = processed_source.ast.each_node(:def, :defs).to_a
          defs.any? && defs.none? { |node| node.defs_type? || node_visibility(node) == :public }
        end

        def spec_paths(path)
          case path
          when %r{\Aapp/controllers/(.+)_controller\.rb\z}
            ["spec/requests/#{$1}_spec.rb", "spec/requests/#{$1}_controller_spec.rb", "spec/controllers/#{$1}_controller_spec.rb"]
          when %r{\Aapp/(.+)\.rb\z} then ["spec/#{$1}_spec.rb"]
          when %r{\Alib/(.+)\.rb\z} then ["spec/lib/#{$1}_spec.rb", "spec/#{$1}_spec.rb"]
          end
        end
      end
    end
  end
end
