# frozen_string_literal: true

require 'simplecov'
SimpleCov.start do
  enable_coverage :branch
  skip '/spec/'
end

require 'gtfs_reader'
require 'stringio'
require 'webmock/rspec'

Dir[File.join(__dir__, 'support', '**', '*.rb')].each { |f| require f }

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.filter_run_when_matching :focus
  config.example_status_persistence_file_path = '.rspec_status'
  config.disable_monkey_patching!
  config.warnings = true
  config.order = :random
  Kernel.srand config.seed

  config.include GtfsHelpers

  # Isolate every example from global state, and capture the log.
  config.before do
    GtfsReader.reset_config!
    GtfsReader::Log.logger = Logger.new(log_output, level: Logger::DEBUG)
    GtfsReader::Log.colorize = false
  end

  config.after do
    FileUtils.remove_entry(@spec_tmpdir) if @spec_tmpdir
    GtfsReader.reset_config!
    GtfsReader::Log.logger = nil
    GtfsReader::Log.colorize = nil
  end
end
