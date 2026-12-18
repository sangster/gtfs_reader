# frozen_string_literal: true

RSpec.describe GtfsReader::SourceUpdater do
  subject(:updater) { described_class.new(:sample, source, **opts) }

  let(:opts) { {} }
  let(:rows) { Hash.new { |h, k| h[k] = [] } }
  let(:source) do
    collected = rows
    GtfsReader::Config::Source.new(:sample).tap do |src|
      src.path(sample_feed_zip)
      src.handlers do
        agency { |row| collected[:agency] << row }
        routes { |row| collected[:routes] << row }
      end
    end
  end

  describe '#update' do
    it 'passes the rows of each handled file to its handler' do
      updater.update
      expect(rows[:agency]).to eq [['DTA', 'Demo Transit Authority', 'http://google.com', 'America/Los_Angeles']]
      expect(rows[:routes].size).to eq 5
    end

    it 'parses values' do
      updater.update
      expect(rows[:routes].first).to include(:bus)
    end

    context 'when hash is true' do
      let(:opts) { { hash: true } }

      it 'gives rows as hashes' do
        updater.update
        expect(rows[:routes].first).to include(route_id: 'AB', route_long_name: 'Airport - Bullfrog', route_type: :bus)
      end
    end

    context 'when parse is false' do
      let(:opts) { { hash: true, parse: false } }

      it 'gives raw values' do
        updater.update
        expect(rows[:routes].first).to include(route_type: '3')
      end
    end

    it 'logs files without a handler' do
      updater.update
      expect(log_output.string).to include('Skipping stops.txt (no handler)')
    end

    it 'removes its temporary files' do
      source
      tmpdirs = []
      allow(Dir).to(receive(:mktmpdir).with('gtfs_reader').and_wrap_original do |m, *a|
        m.call(*a).tap do |d|
          tmpdirs << d
        end
      end)
      updater.update
      expect(tmpdirs).to contain_exactly(satisfy { |dir| !File.exist?(dir) })
    end

    it 'removes its temporary files after an error' do
      source.handlers { agency { |_| raise 'boom' } }
      tmpdirs = []
      allow(Dir).to(receive(:mktmpdir).with('gtfs_reader').and_wrap_original do |m, *a|
        m.call(*a).tap do |d|
          tmpdirs << d
        end
      end)
      expect { updater.update }.to raise_error('boom')
      expect(tmpdirs).to contain_exactly(satisfy { |dir| !File.exist?(dir) })
    end
  end

  describe '#before_callbacks' do
    it 'yields the path and modification time of a local feed' do
      source.before { |id| rows[:ids] << id }
      updater.before_callbacks
      expect(rows[:ids]).to eq ["#{source.path}-#{File.mtime(source.path)}"]
    end

    it 'raises SkipSourceError when the callback returns false' do
      source.before { false }
      expect { updater.before_callbacks }.to raise_error GtfsReader::SkipSourceError
    end

    it 'continues when the callback returns nil' do
      source.before { nil }
      expect { updater.before_callbacks }.not_to raise_error
    end

    it 'does nothing without a callback' do
      expect { updater.before_callbacks }.not_to raise_error
    end
  end

  context 'with a remote feed' do
    let(:url) { 'https://example.com/gtfs/feed.zip' }
    let(:source) do
      collected = rows
      GtfsReader::Config::Source.new(:remote).tap do |src|
        src.url(url)
        src.before { |id| collected[:ids] << id }
        src.handlers { agency { |row| collected[:agency] << row } }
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
        updater.before_callbacks
        expect(rows[:ids]).to eq [expected]
      end
    end

    it 'falls back to the current time' do
      stub_request(:head, url).to_return(status: 200)
      now = Time.now
      allow(Time).to receive(:now).and_return(now)
      updater.before_callbacks
      expect(rows[:ids]).to eq [now.to_s]
    end

    it 'raises HttpError when the download fails' do
      stub_request(:get, url).to_return(status: 500)
      expect { updater.download_source }.to raise_error GtfsReader::HttpError, /HTTP 500/
    end
  end

  context 'with an injected HTTP client' do
    subject(:updater) { described_class.new(:remote, source, http:) }

    let(:http) do
      zip = File.binread(sample_feed_zip)
      Class.new do
        define_method(:download) { |_url, io| io.write(zip) }
        define_method(:head) { |_url| { 'etag' => '"from-custom-client"' } }
      end.new
    end
    let(:source) do
      collected = rows
      GtfsReader::Config::Source.new(:remote).tap do |src|
        src.url('https://example.com/feed.zip')
        src.before { |id| collected[:ids] << id }
        src.handlers { agency { |row| collected[:agency] << row } }
      end
    end

    it 'uses it to fetch the feed, instead of the default client' do
      updater.update
      expect(rows[:ids]).to eq ['"from-custom-client"']
      expect(rows[:agency].size).to eq 1
    end

    it 'needs only #[] on the HEAD response' do
      allow(http).to receive(:head).and_return({ 'last-modified' => 'yesterday' })
      updater.before_callbacks
      expect(rows[:ids]).to eq ['yesterday']
    end
  end

  context 'with a source without a path or url' do
    let(:source) { GtfsReader::Config::Source.new(:nowhere) }

    it { expect { updater.download_source }.to raise_error GtfsReader::Config::SourceDefinitionError }

    it 'raises SourceDefinitionError from before_callbacks' do
      source.before { nil }
      expect { updater.before_callbacks }.to raise_error GtfsReader::Config::SourceDefinitionError
    end
  end

  context 'when the feed is missing a required file' do
    let(:source) do
      files = fixture_files('sample-feed').except('routes.txt')
      GtfsReader::Config::Source.new(:sample).tap { |src| src.path(build_zip(files)) }
    end

    it 'raises RequiredFilenamesMissing' do
      updater.download_source
      expect { updater.check_files }.to raise_error(GtfsReader::RequiredFilenamesMissing) do |e|
        expect(e.filenames).to eq ['routes.txt']
      end
    end
  end

  context 'when a file is missing a required column' do
    let(:source) do
      files = fixture_files('sample-feed').merge('agency.txt' => "agency_name\nDTA\n")
      GtfsReader::Config::Source.new(:sample).tap { |src| src.path(build_zip(files)) }
    end

    it 'raises RequiredColumnsMissing' do
      expect { updater.update }.to raise_error(GtfsReader::RequiredColumnsMissing) do |e|
        expect(e.columns).to eq %i[agency_url agency_timezone]
      end
    end
  end

  context 'when the files are in a directory within the zip' do
    let(:source) do
      files = fixture_files('sample-feed').transform_keys { |name| "google_transit/#{name}" }
      files['__MACOSX/google_transit/._agency.txt'] = "\x00\x05\x16\x07 binary junk".b
      collected = rows
      GtfsReader::Config::Source.new(:nested).tap do |src|
        src.path(build_zip(files))
        src.handlers { agency { |row| collected[:agency] << row } }
      end
    end

    it 'finds them, ignoring macOS metadata' do
      updater.update
      expect(rows[:agency].size).to eq 1
    end
  end

  context 'when a file has a UTF-8 byte order mark' do
    let(:source) do
      files = fixture_files('sample-feed')
      files['agency.txt'] = "﻿#{files['agency.txt']}"
      collected = rows
      GtfsReader::Config::Source.new(:bom).tap do |src|
        src.path(build_zip(files))
        src.handlers { agency { |row| collected[:agency] << row } }
      end
    end

    let(:opts) { { hash: true } }

    it 'reads the first column correctly' do
      updater.update
      expect(rows[:agency].first).to include(agency_id: 'DTA')
    end
  end

  context 'with UTF-8 content and a default internal encoding' do
    around do |example|
      verbose = $VERBOSE
      $VERBOSE = nil
      original = Encoding.default_internal
      Encoding.default_internal = Encoding::UTF_8
      example.run
    ensure
      Encoding.default_internal = original
      $VERBOSE = verbose
    end

    let(:source) do
      collected = rows
      GtfsReader::Config::Source.new(:utf8).tap do |src|
        src.path(fixture_path('gtfs-with-utf8.zip'))
        src.feed_definition { file(:routes) { col :route_long_name } }
        src.handlers { routes { |row| collected[:routes] << row } }
      end
    end

    it 'reads the multibyte characters' do
      updater.update
      expect(rows[:routes].first).to eq ['Chácara Maria Trindade - Terminal Jd. Britania']
    end
  end

  describe 'checking unique values' do
    subject(:updater) { described_class.new(:dupes, source, check_unique:) }

    let(:check_unique) { :raise }
    let(:source) do
      files = fixture_files('sample-feed')
      files['stops.txt'] += "BULLFROG,Bullfrog Again,,36.88,-116.81,,,,,\n"
      collected = rows
      GtfsReader::Config::Source.new(:dupes).tap do |src|
        src.path(build_zip(files))
        src.handlers do
          agency { |row| collected[:agency] << row }
          stops { |row| collected[:stops] << row }
        end
      end
    end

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

    context 'when check_unique is off' do
      let(:check_unique) { false }

      it 'does not read the files an extra time' do
        allow(GtfsReader::FileReader).to receive(:new).and_call_original
        updater.update
        expect(GtfsReader::FileReader).not_to have_received(:new).with(anything, anything,
                                                                       hash_including(check_unique: anything))
      end
    end

    it 'rejects an invalid mode immediately' do
      expect { described_class.new(:dupes, source, check_unique: :yes) }.to raise_error ArgumentError
    end
  end
end
