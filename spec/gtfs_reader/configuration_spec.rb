# frozen_string_literal: true

RSpec.describe GtfsReader::Configuration do
  subject(:config) { described_class.new }

  it { is_expected.to have_attributes(verbose: false, check_unique: false, sources: {}) }
  it { expect(config.http).to be_a GtfsReader::Http }

  describe '#check_unique=' do
    %i[warn raise].each do |mode|
      it "accepts #{mode.inspect}" do
        expect { config.check_unique = mode }.to change(config, :check_unique).to(mode)
      end
    end

    it 'treats nil as false' do
      config.check_unique = :warn
      expect { config.check_unique = nil }.to change(config, :check_unique).to(false)
    end

    it { expect { config.check_unique = true }.to raise_error ArgumentError, /check_unique must be/ }
  end

  describe '#source' do
    it 'creates a source' do
      expect(config.source(:city)).to be_a(GtfsReader::Config::Source).and have_attributes(name: :city)
    end

    it 'yields the source' do
      expect { |b| config.source(:city, &b) }.to yield_with_args(config.source(:city))
    end

    it 'returns the existing source when called again' do
      source = config.source(:city)
      expect(config.source(:city)).to be source
    end
  end

  describe '#sources' do
    before do
      config.source(:b)
      config.source(:a)
    end

    it { expect(config.sources.keys).to eq %i[b a] }

    it 'cannot be changed' do
      expect { config.sources[:c] = nil }.to raise_error FrozenError
    end
  end

  describe '#update' do
    it { expect { config.update(:nope) }.to raise_error GtfsReader::UnknownSourceError, 'No source named :nope' }

    context 'with a source' do
      let(:updater) { instance_double(GtfsReader::SourceUpdater, update: nil) }
      let(:http) { GtfsReader::Http.new }

      before do
        config.http = http
        config.check_unique = :warn
        config.source(:city) { |source| source.path = '/feed.zip' }
        allow(GtfsReader::SourceUpdater).to receive(:new).and_return(updater)
      end

      it 'updates the source with the configured settings' do
        config.update(:city)
        expect(GtfsReader::SourceUpdater).to have_received(:new).with(config.source(:city), http:, check_unique: :warn)
      end

      it 'logs a skipped source, and carries on' do
        allow(updater).to receive(:update).and_raise(GtfsReader::SkipSourceError, 'seen it')
        config.verbose = true
        config.update(:city)
        expect(log_output.string).to include 'Skipping city: seen it'
      end
    end
  end

  describe '#update_all' do
    let(:updater) { instance_double(GtfsReader::SourceUpdater, update: nil) }

    before do
      config.source(:a) { |source| source.path = '/a.zip' }
      config.source(:b) { |source| source.path = '/b.zip' }
      allow(GtfsReader::SourceUpdater).to receive(:new).and_return(updater)
    end

    it 'updates every source, in order' do
      config.update_all
      expect(GtfsReader::SourceUpdater).to have_received(:new).with(config.source(:a), any_args).ordered
      expect(GtfsReader::SourceUpdater).to have_received(:new).with(config.source(:b), any_args).ordered
    end
  end
end
