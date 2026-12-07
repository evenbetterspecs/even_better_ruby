# frozen_string_literal: true

require "rubocop"
require_relative "even_better_ruby/version"
require_relative "even_better_ruby/diff"
require_relative "even_better_ruby/cli"

module EvenBetterRuby
  CONFIG = File.expand_path("../config/default.yml", __dir__)
end

Dir[File.join(__dir__, "rubocop/cop/even_better_ruby/*.rb")].each { |file| require file }
