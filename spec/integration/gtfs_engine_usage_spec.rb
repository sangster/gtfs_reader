# frozen_string_literal: true

# Reads a feed the way the gtfs_engine Rails engine does, to ensure changes to
# gtfs_reader don't break it. See GtfsEngine::Sources in that project.
RSpec.describe 'Usage by gtfs_engine' do
  let(:imported) { Hash.new { |h, k| h[k] = [] } }
  let(:data_set_ids) { [] }
  let(:importer) do
    imports = imported
    lambda do |model, set_id|
      proc do
        bulk do |values, count, total, columns|
          values.each { |v| v << set_id.id }
          imports[model] << { columns: columns + [:data_set_id], values:, count:, total: }
        end
      end
    end
  end

  before do
    zip = sample_feed_zip
    ids = data_set_ids
    import = importer
    set_id = Struct.new(:id).new(-1)

    GtfsReader.config do
      skip_parsing true
      verbose true
    end

    GtfsReader.config.sources.__send__(:sample).tap do |source|
      source.path(zip)
      source.title('Sample Feed')
      source.before do |etag|
        raise GtfsReader::SkipSourceError, "Data Pull already exists for #{etag}" if ids.include?(etag)

        ids << etag
        set_id.id = ids.size
      end
      source.handlers(import, set_id, bulk: 3) do |imp, set|
        agency(&imp.call(:agency, set))
        stops(&imp.call(:stops, set))
        stop_times(&imp.call(:stop_times, set))
      end
    end
  end

  it 'imports each file in batches, with mutable rows of raw values' do
    GtfsReader.update_all!

    expect(imported[:agency]).to eq [{
      columns: %i[agency_id agency_name agency_url agency_timezone data_set_id],
      values: [['DTA', 'Demo Transit Authority', 'http://google.com', 'America/Los_Angeles', 1]],
      count: 1, total: 1
    }]
    expect(imported[:stops].map { |b| [b[:count], b[:total]] }).to eq [[3, 3], [2, 5]]
    expect(imported[:stop_times].sum { |b| b[:count] }).to eq 8
  end

  it 'skips a feed which has already been imported' do
    GtfsReader.update(:sample)
    GtfsReader.update(:sample)

    expect(imported[:agency].size).to eq 1
    expect(log_output.string).to include('Data Pull already exists')
  end
end
