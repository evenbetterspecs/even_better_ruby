# frozen_string_literal: true

require_relative "lib/even_better_ruby/version"

Gem::Specification.new do |spec|
  spec.name = "even_better_ruby"
  spec.version = EvenBetterRuby::VERSION
  spec.authors = ["Glauco Custodio"]
  spec.email = ["glauco.custodio@gmail.com"]
  spec.summary = "Catches the Ruby/Rails review comments you keep repeating, on the lines you changed"
  spec.description = "Deterministic review rules for Ruby and Rails app code. Ships its own CLI so it runs " \
                     "in projects that do not have rubocop in their Gemfile."
  spec.homepage = "https://github.com/evenbetterspecs/even_better_ruby"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.files = Dir["lib/**/*.rb", "config/*.yml", "exe/*", "README.md", "CHANGELOG.md"]
  spec.bindir = "exe"
  spec.executables = ["even_better_ruby"]

  spec.add_dependency "rubocop", "~> 1.72"
  spec.metadata["source_code_uri"] = "https://github.com/evenbetterspecs/even_better_ruby"
  spec.metadata["changelog_uri"] = "https://github.com/evenbetterspecs/even_better_ruby/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "https://github.com/evenbetterspecs/even_better_ruby/issues"
  spec.metadata["rubygems_mfa_required"] = "true"
end
