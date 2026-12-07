# frozen_string_literal: true

require "pathname"

module EvenBetterRuby
  # Runs RuboCop with the gem's config. By default only lines changed since `HEAD` are reported
  # (`--diff[=BASE]` picks another base); `--all` inspects whole files.
  module CLI
    AUTOCORRECT_FLAGS = %w[-a -A -x --autocorrect --autocorrect-all --fix-layout].freeze

    def self.run(argv)
      args = argv.dup
      if args.intersect?(%w[-v --version])
        puts "even_better_ruby #{VERSION} (RuboCop #{RuboCop::Version::STRING})"
        return 0
      end

      return rubocop(args - ["--all"]) if args.include?("--all")

      flag = args.find { |arg| arg == "--diff" || arg.start_with?("--diff=") }
      args.delete(flag)
      if args.intersect?(AUTOCORRECT_FLAGS)
        warn "Autocorrect would rewrite lines outside the diff: run it with --all."
        return 2
      end

      base = flag&.include?("=") ? flag.split("=", 2).last : "HEAD"
      Diff.changed_lines = Diff.compute(base)
      if Diff.changed_lines.empty?
        warn "No changes since #{base}."
        return 0
      end

      # Without explicit paths, inspect only the changed files that the config's Include matches and
      # its Exclude does not (RuboCop inspects excluded files it is given unless forced).
      if args.none? { |arg| File.exist?(arg) }
        cwd = Pathname.new(File.realpath(Dir.pwd))
        files = Diff.changed_lines.keys.map { |file| Pathname.new(file).relative_path_from(cwd).to_s }
        args += ["--only-recognized-file-types", "--force-exclusion", *files]
      end
      # Some cops read the diff and other files (MissingSpec, DuplicateDomainLiteral): a cached result
      # from another diff, or from --all, would be stale.
      rubocop(["--cache", "false", *args])
    rescue ArgumentError => e
      warn e.message
      2
    ensure
      Diff.changed_lines = nil
    end

    def self.rubocop(args)
      # --config makes RuboCop ignore the project's own .rubocop.yml (if any).
      RuboCop::CLI.new.run(["--config", CONFIG, *args])
    end
  end
end
