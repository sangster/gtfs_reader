# frozen_string_literal: true

RSpec.describe GtfsReader do
  it { expect(GtfsReader::VERSION).to match(/\A\d+\.\d+\.\d+/) }

  describe '.config' do
    it { expect(described_class.config).to be_a GtfsReader::Configuration }

    it 'returns the same configuration every time' do
      config = described_class.config
      expect(described_class.config).to be config
    end
  end

  describe '.configure' do
    it 'yields the configuration' do
      expect { |b| described_class.configure(&b) }.to yield_with_args(described_class.config)
    end

    it 'returns the configuration' do
      expect(described_class.configure).to be described_class.config
    end

    it 'keeps settings between calls' do
      described_class.configure { |config| config.check_unique = :warn }
      described_class.configure { |config| config.verbose = true }
      expect(described_class.config).to have_attributes(check_unique: :warn, verbose: true)
    end
  end

  describe '.reset_config!' do
    it 'discards the configuration' do
      old = described_class.config
      described_class.reset_config!
      expect(described_class.config).not_to be old
    end
  end

  describe '.default_feed_definition' do
    it { expect(described_class.default_feed_definition).to be GtfsReader::Config::Defaults::FEED_DEFINITION }
  end

  describe '.open' do
    it 'opens a feed' do
      expect(described_class.open(sample_feed_zip) { |feed| feed.each(:routes).count }).to eq 5
    end

    it "uses the default configuration's HTTP client" do
      zip = File.binread(sample_feed_zip)
      described_class.config.http = Class.new { define_method(:download) { |_url, io| io.write(zip) } }.new
      expect(described_class.open('https://example.com/feed.zip') { |feed| feed.each(:agency).count }).to eq 1
    end

    it 'accepts a feed definition' do
      definition = described_class.default_feed_definition.customize { |f| f.file(:stops) { |file| file.col :extra } }
      described_class.open(sample_feed_zip, feed_definition: definition) do |feed|
        expect(feed.feed_definition).to be definition
      end
    end
  end

  describe '.update' do
    let(:rows) { [] }
    let(:zip) { sample_feed_zip }

    before do
      described_class.configure do |config|
        config.source(:sample) do |source|
          source.path = zip
          source.on(:routes) { |row| rows << row }
        end
      end
    end

    it 'reads the source' do
      described_class.update(:sample)
      expect(rows.size).to eq 5
      expect(rows.first).to include(route_id: 'AB', route_type: :bus)
    end

    it 'logs nothing by default' do
      described_class.update(:sample)
      expect(log_output.string).to be_empty
    end

    it 'logs its progress when verbose' do
      described_class.config.verbose = true
      described_class.update(:sample)
      expect(log_output.string).to include('Updating sample', 'Reading file routes.txt', 'Finished updating sample')
    end

    it { expect { described_class.update(:missing) }.to raise_error GtfsReader::UnknownSourceError, /missing/ }

    context 'with duplicate values' do
      let(:zip) do
        files = fixture_files('sample-feed')
        files['routes.txt'] += "AB,DTA,10,Airport - Bullfrog,,3,,,\n"
        build_zip(files, name: 'dupes.zip')
      end

      it 'ignores them by default' do
        described_class.update(:sample)
        expect(rows.size).to eq 6
      end

      it 'logs them with check_unique :warn, even when not verbose' do
        described_class.config.check_unique = :warn
        described_class.update(:sample)
        message = 'routes.txt: duplicate route_id "AB" on line 7 (first seen on line 2)'
        expect(log_output.string).to match(/\AW, .*#{Regexp.escape(message)}\n\z/)
      end

      it 'raises with check_unique :raise' do
        described_class.config.check_unique = :raise
        expect { described_class.update(:sample) }.to raise_error GtfsReader::DuplicateValueError
        expect(rows).to be_empty
      end
    end

    context 'when the source is skipped' do
      before { described_class.config.verbose = true }

      it 'logs the reason given to SkipSourceError' do
        described_class.config.source(:sample).before { |_| raise GtfsReader::SkipSourceError, 'seen it' }
        described_class.update(:sample)
        expect(log_output.string).to include('Skipping sample: seen it')
        expect(rows).to be_empty
      end

      it 'skips the source when before returns false' do
        described_class.config.source(:sample).before { |_| false }
        described_class.update(:sample)
        expect(log_output.string).to include('Skipping sample: before callback returned false')
        expect(rows).to be_empty
      end

      it 'omits the reason when SkipSourceError has no message' do
        described_class.config.source(:sample).before { |_| raise GtfsReader::SkipSourceError }
        described_class.update(:sample)
        expect(log_output.string).to match(/Skipping sample$/)
      end
    end
  end

  describe '.update_all' do
    it 'updates every source in the default configuration' do
      allow(described_class.config).to receive(:update_all)
      described_class.update_all
      expect(described_class.config).to have_received(:update_all)
    end
  end
end
