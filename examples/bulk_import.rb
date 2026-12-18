# frozen_string_literal: true

# Reads a GTFS feed's stops in batches, as you might to insert them into a
# database, skipping the feed if it has already been read.
#
# Usage: ruby examples/bulk_import.rb [PATH]

require_relative '../lib/gtfs_reader'

zip_path = ARGV.first || '/tmp/sample-feed.zip'

# Stands in for a database table of the feeds already imported.
imported_feeds = []

GtfsReader.configure do |config|
  config.source(:sample) do |source|
    source.path = zip_path

    # Returning false skips the feed.
    source.before do |identifier|
      next false if imported_feeds.include?(identifier)

      imported_feeds << identifier
    end

    # Raw strings, as a database would be given them.
    source.on_batch(:stops, size: 100, parse: false) do |batch|
      records = batch.rows.map { |row| batch.columns.zip(row).to_h }
      puts "Imported #{batch.size} stops (#{batch.total} so far), e.g. #{records.first[:stop_name]}"
    end
  end
end

GtfsReader.update(:sample)
GtfsReader.update(:sample) # Skipped: this version of the feed was already imported
puts "Imported feeds: #{imported_feeds.inspect}"
