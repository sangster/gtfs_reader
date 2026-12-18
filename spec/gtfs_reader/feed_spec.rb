# frozen_string_literal: true

RSpec.describe GtfsReader::Feed do
  subject(:feed) { described_class.new(location, **opts).tap { |f| opened << f } }

  let(:location) { sample_feed_zip }
  let(:opts) { {} }
  let(:opened) { [] }

  after { opened.each(&:close) }

  # Records the temporary directories created by Feeds.
  def track_tmpdirs
    location # Create the fixture first, which uses a temporary directory of its own
    [].tap do |tmpdirs|
      allow(Dir).to(receive(:mktmpdir).with('gtfs_reader').and_wrap_original do |m, *a|
        m.call(*a).tap { |dir| tmpdirs << dir }
      end)
    end
  end

  it { is_expected.to have_attributes(location:, remote?: false, closed?: false) }
  it { expect(feed.feed_definition).to be GtfsReader.default_feed_definition }

  it 'accepts a Pathname' do
    expect(described_class.new(Pathname(location)).location).to eq location
  end

  describe '.open' do
    it 'yields the feed, and closes it afterwards' do
      opened = nil
      described_class.open(location) { |f| opened = f }
      expect(opened).to be_a(described_class).and be_closed
    end

    it "returns the block's result" do
      expect(described_class.open(location) { :result }).to eq :result
    end

    it 'closes the feed after an error' do
      opened = nil
      expect { described_class.open(location) { |f| (opened = f) && raise('boom') } }.to raise_error 'boom'
      expect(opened).to be_closed
    end

    it 'returns an open feed without a block' do
      feed = described_class.open(location)
      expect(feed).not_to be_closed
    ensure
      feed&.close
    end
  end

  describe '#files' do
    it 'lists the files in the feed, in the order they are defined' do
      expect(feed.files.map(&:name)).to eq %i[
        agency stops routes trips stop_times calendar calendar_dates fare_attributes frequencies
      ]
    end
  end

  describe '#file?' do
    it { expect(feed.file?(:stops)).to be true }
    it { expect(feed.file?(:shapes)).to be false }
    it { expect(feed.file?(:not_defined)).to be false }
  end

  describe '#each' do
    it 'yields each row as a hash of parsed values' do
      expect(feed.each(:routes).first).to include(route_id: 'AB', route_type: :bus)
    end

    it 'gives arrays, when asked' do
      expect(feed.each(:agency, as: :array).first).to eq ['DTA', 'Demo Transit Authority', 'http://google.com',
                                                          'America/Los_Angeles']
    end

    it 'gives raw values, when asked' do
      expect(feed.each(:routes, parse: false).first).to include(route_type: '3')
    end

    it 'returns a reusable Enumerator without a block' do
      routes = feed.each(:routes)
      expect([routes.count, routes.count]).to eq [5, 5]
    end

    it 'can be iterated lazily' do
      expect(feed.each(:routes).lazy.map { |r| r[:route_id] }.first(2)).to eq %w[AB BFC]
    end

    it 'yields nothing for a defined file which is not in the feed' do
      expect(feed.each(:shapes).to_a).to eq []
    end

    it { expect { feed.each(:nope) }.to raise_error ArgumentError, ':nope is not a file in the feed definition' }
    it { expect { feed.each(:stops, as: :csv) }.to raise_error ArgumentError, /as: must be one of/ }
  end

  describe '#open_file' do
    it 'yields a FileReader for the file' do
      feed.open_file(:stops) { |reader| expect(reader).to be_a(GtfsReader::FileReader).and have_attributes(filename: 'stops.txt') }
    end

    it 'passes options to the reader' do
      expect(feed.open_file(:routes, hash: false, parse: false, &:first)).to include('3')
    end

    it { expect { feed.open_file(:shapes) { nil } }.to raise_error GtfsReader::MissingFileError, /shapes.txt is not in/ }
  end

  describe '#validate' do
    it { expect(feed.validate).to be feed }

    it 'logs the files found' do
      feed.validate
      expect(log_output.string).to include('agency.txt [✔]', 'shapes.txt [✘]')
    end

    context 'when the feed is missing a required file' do
      let(:location) { build_zip(fixture_files('sample-feed').except('routes.txt')) }

      it 'raises RequiredFilenamesMissing' do
        expect { feed.validate }.to raise_error(GtfsReader::RequiredFilenamesMissing) { |e| expect(e.filenames).to eq ['routes.txt'] }
      end
    end

    context 'when a file is missing a required column' do
      let(:location) { build_zip(fixture_files('sample-feed').merge('agency.txt' => "agency_name\nDTA\n")) }

      it 'raises RequiredColumnsMissing' do
        expect { feed.validate }.to raise_error(GtfsReader::RequiredColumnsMissing) do |e|
          expect(e.columns).to eq %i[agency_url agency_timezone]
        end
      end
    end

    context 'with a repeated unique value' do
      let(:location) do
        files = fixture_files('sample-feed')
        files['stops.txt'] += "BULLFROG,Bullfrog Again,,36.88,-116.81,,,,,\n"
        build_zip(files)
      end

      it 'does not check unique values by default' do
        expect { feed.validate }.not_to raise_error
      end

      it 'raises with check_unique: :raise' do
        expect { feed.validate(check_unique: :raise) }
          .to raise_error GtfsReader::DuplicateValueError, /stops.txt: duplicate stop_id "BULLFROG"/
      end

      it 'logs with check_unique: :warn' do
        feed.validate(check_unique: :warn)
        expect(log_output.string).to include('duplicate stop_id "BULLFROG" on line 7 (first seen on line 4)')
      end

      it 'does not parse the checked values' do
        allow(GtfsReader::FileReader).to receive(:new).and_call_original
        feed.validate(check_unique: :warn)
        expect(GtfsReader::FileReader).to have_received(:new).with(anything, feed.feed_definition[:stops],
                                                                   parse: false, check_unique: :warn)
      end
    end

    it 'rejects an invalid check_unique mode' do
      expect { feed.validate(check_unique: :yes) }.to raise_error ArgumentError
    end
  end

  describe '#close' do
    it 'removes the temporary files' do
      tmpdirs = track_tmpdirs
      feed.close
      expect(tmpdirs).to contain_exactly(satisfy { |dir| !File.exist?(dir) })
    end

    it 'can be called again' do
      feed.close
      expect { feed.close }.not_to raise_error
    end
  end

  context 'when the zip file is invalid' do
    let(:location) { File.join(spec_tmpdir, 'bad.zip').tap { |path| File.write(path, 'not a zip') } }

    it 'raises, removing the temporary files' do
      tmpdirs = track_tmpdirs
      expect { feed }.to raise_error Zip::Error
      expect(tmpdirs).to contain_exactly(satisfy { |dir| !File.exist?(dir) })
    end
  end

  context 'with a remote feed' do
    let(:location) { 'https://example.com/gtfs/feed.zip' }

    it 'downloads and reads it' do
      stub_request(:get, location).to_return(body: File.binread(sample_feed_zip))
      expect(feed).to be_remote
      expect(feed.each(:agency).count).to eq 1
    end

    it 'raises HttpError when the download fails' do
      stub_request(:get, location).to_return(status: 500)
      expect { feed }.to raise_error GtfsReader::HttpError, /HTTP 500/
    end

    it 'uses an injected HTTP client' do
      zip = File.binread(sample_feed_zip)
      http = Class.new { define_method(:download) { |_url, io| io.write(zip) } }.new
      expect(described_class.new(location, http:).each(:agency).count).to eq 1
    end
  end

  context 'with a custom feed definition' do
    let(:opts) do
      { feed_definition: GtfsReader::Config::FeedDefinition.new { |f| f.file(:routes) { |file| file.col :route_id } } }
    end

    it 'extracts and reads only the defined files and columns' do
      expect(feed.files.map(&:name)).to eq [:routes]
      expect(feed.each(:routes).first).to eq(route_id: 'AB')
    end
  end

  context 'when the files are in a directory within the zip' do
    let(:location) do
      files = fixture_files('sample-feed').transform_keys { |name| "google_transit/#{name}" }
      files['__MACOSX/google_transit/._agency.txt'] = "\x00\x05\x16\x07 binary junk".b
      build_zip(files)
    end

    it 'finds them, ignoring macOS metadata' do
      expect(feed.each(:agency).first).to include(agency_id: 'DTA')
    end
  end

  context 'when a file has a UTF-8 byte order mark' do
    let(:location) do
      files = fixture_files('sample-feed')
      files['agency.txt'] = "﻿#{files['agency.txt']}"
      build_zip(files)
    end

    it 'reads the first column correctly' do
      expect(feed.each(:agency).first).to include(agency_id: 'DTA')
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

    let(:location) { fixture_path('gtfs-with-utf8.zip') }
    let(:opts) do
      { feed_definition: GtfsReader::Config::FeedDefinition.new { |f| f.file(:routes) { |file| file.col :route_long_name } } }
    end

    it 'reads the multibyte characters' do
      expect(feed.each(:routes).first).to eq(route_long_name: 'Chácara Maria Trindade - Terminal Jd. Britania')
    end
  end
end
