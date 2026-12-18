# frozen_string_literal: true

# Reads a GTFS feed from a zip file on the local machine.
#
# Usage: ruby examples/simple_path.rb [PATH] [--verbose]

require_relative '../lib/gtfs_reader'

zip_path = ARGV.find { |arg| !arg.start_with?('--') } || '/tmp/sample-feed.zip'
verbose = ARGV.include?('--verbose')

GtfsReader.config do
  verbose verbose
  return_hashes true

  sources do
    sample do
      path zip_path
      before { |id| puts "Processing feed #{id}..." }
      handlers do
        agency { |row| puts "Read Agency: #{row[:agency_name]}" }
        routes { |row| puts "Read Route: #{row[:route_long_name]}" }
      end
    end
  end
end

GtfsReader.update(:sample)
