# frozen_string_literal: true

RSpec.describe GtfsReader do
  it { expect(GtfsReader::VERSION).to match(/\A\d+\.\d+\.\d+/) }

  describe '.config' do
    it { expect(described_class.config).to be_a GtfsReader::Configuration }

    it 'returns the same configuration every time' do
      config = described_class.config
      expect(described_class.config).to be config
    end

    it 'yields the configuration, followed by any arguments' do
      expect { |b| described_class.config(:arg, &b) }.to yield_with_args(described_class.config, :arg)
    end

    it 'evaluates the block on the configuration' do
      described_class.config { verbose true }
      expect(described_class.config.verbose).to be true
    end

    it 'keeps settings between calls' do
      described_class.config { return_hashes true }
      described_class.config { verbose true }
      expect(described_class.config).to have_attributes(return_hashes: true, verbose: true)
    end

    it { expect { described_class.config('arg') }.to raise_error ArgumentError, 'arguments given without a block' }

    it 'defines the settings' do
      expect(described_class.config)
        .to have_attributes(verbose: nil, skip_parsing: nil, return_hashes: nil, check_unique: nil)
    end

    it { expect(described_class.config.sources).to be_a GtfsReader::Config::Sources }
    it { expect(described_class.config.feed_definition).to be_a GtfsReader::Config::FeedDefinition }
  end

  describe '.reset_config!' do
    it 'discards the configuration' do
      old = described_class.config
      described_class.reset_config!
      expect(described_class.config).not_to be old
    end
  end

  describe '.update' do
    let(:rows) { [] }

    before do
      zip = sample_feed_zip
      collected = rows
      described_class.config do
        sources do
          sample do
            path zip
            handlers { routes { |row| collected << row } }
          end
        end
      end
    end

    it 'reads the source' do
      described_class.update(:sample)
      expect(rows.size).to eq 5
    end

    it 'gives rows as arrays of parsed values by default' do
      described_class.update(:sample)
      expect(rows.first).to eq ['AB', 'DTA', '10', 'Airport - Bullfrog', nil, :bus, nil, nil, nil]
    end

    it 'gives rows as hashes with return_hashes' do
      described_class.config { return_hashes true }
      described_class.update(:sample)
      expect(rows.first).to include(route_id: 'AB', route_type: :bus)
    end

    it 'gives raw values with skip_parsing' do
      described_class.config { skip_parsing true }
      described_class.update(:sample)
      expect(rows.first).to include('3')
    end

    it 'logs nothing by default' do
      described_class.update(:sample)
      expect(log_output.string).to be_empty
    end

    it 'logs its progress when verbose' do
      described_class.config { verbose true }
      described_class.update(:sample)
      expect(log_output.string).to include('Updating sample', 'Reading file routes.txt', 'Finished updating sample')
    end

    it { expect { described_class.update(:missing) }.to raise_error GtfsReader::UnknownSourceError, /missing/ }

    context 'with duplicate values' do
      before do
        files = fixture_files('sample-feed')
        files['routes.txt'] += "AB,DTA,10,Airport - Bullfrog,,3,,,\n"
        zip = build_zip(files, name: 'dupes.zip')
        described_class.config.sources.sample { path zip }
      end

      it 'ignores them by default' do
        described_class.update(:sample)
        expect(rows.size).to eq 6
      end

      it 'logs them with check_unique :warn, even when not verbose' do
        described_class.config { check_unique :warn }
        described_class.update(:sample)
        message = 'routes.txt: duplicate route_id "AB" on line 7 (first seen on line 2)'
        expect(log_output.string).to match(/\AW, .*#{Regexp.escape(message)}\n\z/)
      end

      it 'raises with check_unique :raise' do
        described_class.config { check_unique :raise }
        expect { described_class.update(:sample) }.to raise_error GtfsReader::DuplicateValueError
        expect(rows).to be_empty
      end
    end

    context 'when the source is skipped' do
      before { described_class.config { verbose true } }

      it 'logs the reason given to SkipSourceError' do
        described_class.config.sources.sample { before { |_| raise GtfsReader::SkipSourceError, 'seen it' } }
        described_class.update(:sample)
        expect(log_output.string).to include('Skipping sample: seen it')
        expect(rows).to be_empty
      end

      it 'skips the source when before returns false' do
        described_class.config.sources.sample { before { |_| false } }
        described_class.update(:sample)
        expect(log_output.string).to include('Skipping sample: before callback returned false')
        expect(rows).to be_empty
      end

      it 'omits the reason when SkipSourceError has no message' do
        described_class.config.sources.sample { before { |_| raise GtfsReader::SkipSourceError } }
        described_class.update(:sample)
        expect(log_output.string).to match(/Skipping sample$/)
      end
    end
  end

  describe '.update_all!' do
    it 'updates every source' do
      described_class.config do
        sources do
          one { nil }
          two { nil }
        end
      end
      allow(described_class).to receive(:update)

      described_class.update_all!
      expect(described_class).to have_received(:update).with(:one).ordered
      expect(described_class).to have_received(:update).with(:two).ordered
    end
  end
end
