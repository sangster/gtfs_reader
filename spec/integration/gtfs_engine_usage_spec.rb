# frozen_string_literal: true

# Reads a feed the way the gtfs_engine Rails engine will, to ensure changes to
# gtfs_reader don't break it. See GtfsEngine::Sources in that project.
RSpec.describe 'Usage by gtfs_engine' do
  let(:imported) { Hash.new { |h, k| h[k] = [] } }
  let(:data_set_ids) { [] }

  # Stands in for GtfsEngine::Sources#bulk_importer.
  def import(model, data_set)
    lambda do |batch|
      batch.rows.each { |row| row << data_set.id }
      imported[model] << { columns: batch.columns + [:data_set_id], rows: batch.rows, size: batch.size,
                           total: batch.total }
    end
  end

  before do
    data_set = Struct.new(:id).new(-1)

    GtfsReader.configure do |config|
      config.verbose = true

      config.source(:sample) do |source|
        source.path = sample_feed_zip
        source.title = 'Sample Feed'

        source.before do |etag|
          raise GtfsReader::SkipSourceError, "Data Pull already exists for #{etag}" if data_set_ids.include?(etag)

          data_set_ids << etag
          data_set.id = data_set_ids.size
        end

        %i[agency stops stop_times].each do |file|
          source.on_batch(file, size: 3, parse: false, &import(file, data_set))
        end
      end
    end
  end

  it 'imports each file in batches, with mutable rows of raw values' do
    GtfsReader.update_all

    expect(imported[:agency]).to eq [{
      columns: %i[agency_id agency_name agency_url agency_timezone data_set_id],
      rows: [['DTA', 'Demo Transit Authority', 'http://google.com', 'America/Los_Angeles', 1]],
      size: 1, total: 1
    }]
    expect(imported[:stops].map { |b| [b[:size], b[:total]] }).to eq [[3, 3], [2, 5]]
    expect(imported[:stop_times].sum { |b| b[:size] }).to eq 8
  end

  it 'skips a feed which has already been imported' do
    GtfsReader.update(:sample)
    GtfsReader.update(:sample)

    expect(imported[:agency].size).to eq 1
    expect(log_output.string).to include('Data Pull already exists')
  end
end
