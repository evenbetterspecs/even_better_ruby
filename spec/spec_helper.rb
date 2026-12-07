# frozen_string_literal: true

require "fileutils"
require "json"
require "stringio"
require "tmpdir"
require "even_better_ruby"

module CopHelper
  # Runs the gem's CLI config against `source` and returns the offending cop names (or another offense `field`).
  def offenses(source, path: "app/models/example.rb", field: "cop_name")
    Dir.mktmpdir do |dir|
      path = File.join(dir, path)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, source)
      stdout = $stdout
      $stdout = StringIO.new
      RuboCop::CLI.new.run(["--config", EvenBetterRuby::CONFIG, "--cache", "false", "--format", "json", path])
      JSON.parse($stdout.string).fetch("files").flat_map { |file| file["offenses"].map { |o| o[field] } }
    ensure
      $stdout = stdout
    end
  end
end

RSpec.configure do |config|
  config.include CopHelper
  config.disable_monkey_patching!
  config.define_derived_metadata { |meta| meta[:aggregate_failures] = true }
end
