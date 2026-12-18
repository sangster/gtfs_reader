# frozen_string_literal: true

# Reads a GTFS feed from a remote URL.
#
# Usage: ruby examples/simple_url.rb [URL] [--verbose]

require_relative '../lib/gtfs_reader'

feed_url = ARGV.find { |arg| !arg.start_with?('--') } || 'https://example.com/sample-feed.zip'
verbose = ARGV.include?('--verbose')

GtfsReader.config do
  verbose verbose
  return_hashes true

  sources do
    sample do
      url feed_url
      before { |id| puts "Processing feed #{id}..." }
      handlers do
        agency { |row| puts "Read Agency: #{row[:agency_name]}" }
        routes { |row| puts "Read Route: #{row[:route_long_name]}" }
      end
    end
  end
end

GtfsReader.update(:sample)
