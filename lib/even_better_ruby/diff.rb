# frozen_string_literal: true

require "open3"

module EvenBetterRuby
  # Limits a run to the lines added or changed since a git revision (`--diff`).
  module Diff
    HUNK = /\A@@ -\S+ \+(\d+)(?:,(\d+))? @@/
    WHOLE_FILE = [1..].freeze
    QUOTED_SNAKE_CASE = /(["'])([a-z][a-z0-9]*(?:_[a-z0-9]+)+)\1/
    # Cops whose offense covers a whole method or class: reported when any line inside it changed,
    # since growing a long method rarely touches its `def` line.
    WHOLE_RANGE_COPS = %r{\A(Metrics/|EvenBetterRuby/GrowingLargeFile\z)}

    class << self
      # { absolute path => [line ranges] } while a `--diff` run is active, nil otherwise.
      # New and untracked files map to WHOLE_FILE.
      attr_reader :changed_lines

      def changed_lines=(lines)
        @literal_files = nil
        @changed_lines = lines
      end

      # Changed line ranges per file since `base`. Untracked files count as changed in full,
      # like RuboCop's `--changed`.
      def compute(base)
        root = git("rev-parse", "--show-toplevel").chomp
        lines = parse(git("diff", "-U0", "--no-color", "--no-ext-diff", "--src-prefix=a/", "--dst-prefix=b/", base), root)
        git("ls-files", "--others", "--exclude-standard", "--full-name", chdir: root).each_line do |path|
          lines[File.join(root, path.chomp)] = WHOLE_FILE
        end
        lines
      end

      def parse(diff, root)
        file = nil
        added = false
        diff.each_line.with_object({}) do |line, lines|
          if line.start_with?("--- ")
            added = line.chomp == "--- /dev/null"
          elsif line.start_with?("+++ ")
            path = line.chomp.chomp("\t").delete_prefix("+++ ")
            file = path == "/dev/null" ? nil : File.join(root, path.delete_prefix("b/"))
            lines[file] = WHOLE_FILE if file && added
            file = nil if added
          elsif file && (hunk = HUNK.match(line))
            start = hunk[1].to_i
            count = (hunk[2] || 1).to_i
            (lines[file] ||= []) << (start...start + count) if count.positive?
          end
        end
      end

      def changed?(file, line)
        touched?(file, line..line)
      end

      def touched?(file, lines)
        # git reports real paths; RuboCop may hold a symlinked one (e.g. /tmp on macOS).
        changed_lines.fetch(File.realpath(file), []).any? { |range| range.cover?(lines.first) || lines.cover?(range.first) }
      end

      def new_file?(file)
        changed_lines.fetch(File.realpath(file), nil).equal?(WHOLE_FILE)
      end

      # { snake_case string literal => [files] } for the quoted literals on changed lines of app code.
      # shortcut: a text scan, so a quoted word in a comment counts too; parse the files if that gets noisy.
      def literal_files
        @literal_files ||= changed_lines.each_with_object({}) do |(file, ranges), found|
          next if !file.end_with?(".rb", ".rake") || file.match?(%r{/(spec|test|db)/}) || !File.file?(file)

          File.foreach(file).with_index(1) do |text, number|
            next unless ranges.any? { |range| range.cover?(number) }

            text.scan(QUOTED_SNAKE_CASE) { |_, literal| found[literal] = (found[literal] || []) | [file] }
          end
        end
      end

      private

      def git(*args, chdir: Dir.pwd)
        output, error, status = Open3.capture3("git", *args, chdir: chdir)
        raise ArgumentError, "git #{args.first} failed: #{error.strip}" unless status.success?

        output
      end
    end

    # Drops offenses outside the changed lines. Hooked after RuboCop's result cache, so the cache
    # keeps full results, and before reporting, so every formatter and the exit code agree.
    module RunnerFilter
      private

      def process_file(file)
        offenses = super
        return offenses unless Diff.changed_lines

        offenses.select do |offense|
          lines = WHOLE_RANGE_COPS.match?(offense.cop_name) ? offense.line..offense.last_line : offense.line..offense.line
          Diff.touched?(file, lines)
        end.freeze
      end
    end
  end
end

RuboCop::Runner.prepend(EvenBetterRuby::Diff::RunnerFilter)
