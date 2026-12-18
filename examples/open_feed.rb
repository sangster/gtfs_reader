# frozen_string_literal: true

# Reads a few things from a GTFS feed, without configuring a source.
#
# Usage: ruby examples/open_feed.rb [PATH_OR_URL]

require_relative '../lib/gtfs_reader'

location = ARGV.first || '/tmp/sample-feed.zip'

GtfsReader.open(location) do |feed|
  puts "Files: #{feed.files.map(&:filename).join(', ')}"

  feed.each(:agency) { |agency| puts "Agency: #{agency[:agency_name]} (#{agency[:agency_timezone]})" }

  buses = feed.each(:routes).lazy.select { |route| route[:route_type] == :bus }
  puts "First bus routes: #{buses.map { |route| route[:route_short_name] }.first(3).join(', ')}"

  last_arrival = feed.each(:stop_times).filter_map { |stop_time| stop_time[:arrival_time] }.max
  puts "Last arrival: #{last_arrival}"
end
