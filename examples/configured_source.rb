# frozen_string_literal: true

# Reads a GTFS feed configured as a source, from a local zip file or a URL.
#
# Usage: ruby examples/configured_source.rb [PATH_OR_URL] [--verbose]

require_relative '../lib/gtfs_reader'

location = ARGV.find { |arg| !arg.start_with?('--') } || '/tmp/sample-feed.zip'

GtfsReader.configure do |config|
  config.verbose = ARGV.include?('--verbose')
  config.check_unique = :warn

  config.source(:sample) do |source|
    if location.match?(%r{\Ahttps?://})
      source.url = location
    else
      source.path = location
    end

    source.before { |identifier| puts "Processing feed #{identifier}..." }
    source.on(:agency) { |agency| puts "Read Agency: #{agency[:agency_name]}" }
    source.on(:routes) { |route| puts "Read Route: #{route[:route_long_name]} (#{route[:route_type]})" }
  end
end

GtfsReader.update(:sample)
