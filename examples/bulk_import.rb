# frozen_string_literal: true

# Reads a GTFS feed's stops in batches, as you might to insert them into a
# database, skipping the feed if it has already been read.
#
# Usage: ruby examples/bulk_import.rb [PATH]

require_relative '../lib/gtfs_reader'

zip_path = ARGV.first || '/tmp/sample-feed.zip'

# Stands in for a database table of the feeds already imported.
imported_feeds = []

GtfsReader.config do
  sources do
    sample do
      path zip_path

      before do |id|
        next false if imported_feeds.include?(id)

        imported_feeds << id
      end

      handlers(bulk: 100) do
        stops do
          bulk do |values, count, total, columns|
            records = values.map { |row| columns.zip(row).to_h }
            puts "Imported #{count} stops (#{total} so far), e.g. #{records.first[:stop_name]}"
          end
        end
      end
    end
  end
end

GtfsReader.update(:sample)
GtfsReader.update(:sample) # Skipped: this version of the feed was already imported
puts "Imported feeds: #{imported_feeds.inspect}"
