# frozen_string_literal: true

RSpec.describe GtfsReader::SourceUpdater do
  subject(:updater) { described_class.new(source, **opts) }

  let(:opts) { {} }
  let(:rows) { Hash.new { |h, k| h[k] = [] } }
  let(:zip) { sample_feed_zip }
  let(:source) do
    GtfsReader::Config::Source.new(:sample).tap do |src|
      src.path = zip
      src.on(:agency) { |row| rows[:agency] << row }
      src.on(:routes) { |row| rows[:routes] << row }
    end
  end

  it { expect(updater.source).to be source }

  describe '#update' do
    it 'gives the rows of each handled file to its handler' do
      updater.update
      expect(rows[:agency]).to eq [{ agency_id: 'DTA', agency_name: 'Demo Transit Authority',
                                     agency_url: 'http://google.com', agency_timezone: 'America/Los_Angeles' }]
      expect(rows[:routes].size).to eq 5
    end

    it "uses each handler's options" do
      source.on(:routes, as: :array, parse: false) { |row| rows[:routes] << row }
      updater.update
      expect(rows[:routes].first).to include('AB', '3')
    end

    it 'gives batches to batch handlers' do
      source.on_batch(:routes, size: 2) { |batch| rows[:batches] << [batch.size, batch.total] }
      updater.update
      expect(rows[:batches]).to eq [[2, 2], [2, 4], [1, 5]]
    end

    it 'logs files without a handler' do
      GtfsReader::Log.logger.level = Logger::INFO
      updater.update
      expect(log_output.string).to include('Skipping stops.txt (no handler)')
    end

    context 'when the feed is invalid' do
      let(:zip) { build_zip(fixture_files('sample-feed').except('routes.txt')) }

      it 'raises before giving rows to the handlers' do
        expect { updater.update }.to raise_error GtfsReader::RequiredFilenamesMissing
        expect(rows).to be_empty
      end
    end

    it 'removes its temporary files after an error' do
      source.on(:agency) { |_| raise 'boom' }
      tmpdirs = []
      allow(Dir).to(receive(:mktmpdir).with('gtfs_reader').and_wrap_original do |m, *a|
        m.call(*a).tap { |dir| tmpdirs << dir }
      end)
      expect { updater.update }.to raise_error('boom')
      expect(tmpdirs).to contain_exactly(satisfy { |dir| !File.exist?(dir) })
    end

    context 'with a source without a path or url' do
      let(:source) { GtfsReader::Config::Source.new(:nowhere) }

      it { expect { updater.update }.to raise_error GtfsReader::Config::SourceDefinitionError, /must have a path or url/ }
    end

    context 'with a custom feed definition' do
      let(:zip) { fixture_path('gtfs-with-utf8.zip') }
      let(:source) do
        GtfsReader::Config::Source.new(:custom).tap do |src|
          src.path = zip
          src.feed_definition = GtfsReader::Config::FeedDefinition.new { |f| f.file(:routes) { |file| file.col :route_id } }
          src.on(:routes) { |row| rows[:routes] << row }
        end
      end

      it 'reads the feed with it' do
        updater.update
        expect(rows[:routes].first.keys).to eq [:route_id]
      end
    end
  end

  describe 'the before callback' do
    it 'is given the path and modification time of a local feed' do
      source.before { |id| rows[:ids] << id }
      updater.update
      expect(rows[:ids]).to eq ["#{source.path}-#{File.mtime(source.path)}"]
    end

    it 'skips the source when it returns false' do
      source.before { false }
      expect { updater.update }.to raise_error GtfsReader::SkipSourceError, 'before callback returned false'
      expect(rows).to be_empty
    end

    it 'does not skip the source when it returns nil' do
      source.before { nil }
      updater.update
      expect(rows[:agency].size).to eq 1
    end
  end

  context 'with a remote feed' do
    let(:url) { 'https://example.com/gtfs/feed.zip' }
    let(:source) do
      GtfsReader::Config::Source.new(:remote).tap do |src|
        src.url = url
        src.before { |id| rows[:ids] << id }
        src.on(:agency) { |row| rows[:agency] << row }
      end
    end

    before { stub_request(:get, url).to_return(body: File.binread(sample_feed_zip)) }

    it 'downloads and reads the feed' do
      stub_request(:head, url).to_return(headers: { 'ETag' => '"etag-1"' })
      updater.update
      expect(rows[:agency].size).to eq 1
    end

    {
      { 'ETag' => '"etag-1"', 'Last-Modified' => 'Tue, 01 Jan 2030 00:00:00 GMT' } => '"etag-1"',
      { 'Last-Modified' => 'Tue, 01 Jan 2030 00:00:00 GMT', 'Content-Length' => '123' } =>
        'Tue, 01 Jan 2030 00:00:00 GMT',
      { 'Content-Length' => '123' } => '123'
    }.each do |headers, expected|
      it "identifies the feed by #{expected} given #{headers.keys.join(', ')}" do
        stub_request(:head, url).to_return(headers:)
        updater.update
        expect(rows[:ids]).to eq [expected]
      end
    end

    it 'falls back to the current time' do
      stub_request(:head, url).to_return(status: 200)
      now = Time.now
      allow(Time).to receive(:now).and_return(now)
      updater.update
      expect(rows[:ids]).to eq [now.to_s]
    end
  end

  context 'with an injected HTTP client' do
    let(:opts) { { http: } }
    let(:http) do
      zip = File.binread(sample_feed_zip)
      Class.new do
        define_method(:download) { |_url, io| io.write(zip) }
        define_method(:head) { |_url| { 'etag' => '"from-custom-client"' } }
      end.new
    end
    let(:source) do
      GtfsReader::Config::Source.new(:remote).tap do |src|
        src.url = 'https://example.com/feed.zip'
        src.before { |id| rows[:ids] << id }
        src.on(:agency) { |row| rows[:agency] << row }
      end
    end

    it 'uses it to fetch the feed, instead of the default client' do
      updater.update
      expect(rows[:ids]).to eq ['"from-custom-client"']
      expect(rows[:agency].size).to eq 1
    end

    it 'needs only #[] on the HEAD response' do
      allow(http).to receive(:head).and_return({ 'last-modified' => 'yesterday' })
      updater.update
      expect(rows[:ids]).to eq ['yesterday']
    end
  end

  describe 'checking unique values' do
    let(:opts) { { check_unique: } }
    let(:check_unique) { :raise }
    let(:zip) do
      files = fixture_files('sample-feed')
      files['stops.txt'] += "BULLFROG,Bullfrog Again,,36.88,-116.81,,,,,\n"
      build_zip(files)
    end

    before { source.on(:stops) { |row| rows[:stops] << row } }

    it 'raises before any rows are given to the handlers' do
      expect do
        updater.update
      end.to raise_error GtfsReader::DuplicateValueError, /stops.txt: duplicate stop_id "BULLFROG"/
      expect(rows).to be_empty
    end

    context 'when check_unique is :warn' do
      let(:check_unique) { :warn }

      it 'logs the duplicate and reads every row' do
        updater.update
        expect(log_output.string).to include('duplicate stop_id "BULLFROG" on line 7 (first seen on line 4)')
        expect(rows[:stops].size).to eq 6
      end
    end

    it 'rejects an invalid mode immediately' do
      expect { described_class.new(source, check_unique: :yes) }.to raise_error ArgumentError
    end
  end
end
