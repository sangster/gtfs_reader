# frozen_string_literal: true

RSpec.describe GtfsReader::Config::Source do
  subject(:source) { described_class.new(:city) }

  let(:url) { 'https://example.com/feed.zip' }
  let(:path) { '/tmp/feed.zip' }

  it { is_expected.to have_attributes(name: :city, title: nil, url: nil, path: nil, location: nil) }
  it { is_expected.to have_attributes(before_callback: nil, handlers: {}) }
  it { expect(source.feed_definition).to be GtfsReader::Config::Defaults::FEED_DEFINITION }

  describe '#title=' do
    it { expect { source.title = 'City Transit' }.to change(source, :title).from(nil).to('City Transit') }
  end

  describe '#url=' do
    it { expect { source.url = url }.to change(source, :url).from(nil).to(url) }

    context 'when a path has already been given' do
      before { source.path = path }

      it { expect { source.url = url }.to raise_error GtfsReader::Config::SourceDefinitionError, /already has a path/ }

      it 'does not set the url' do
        expect do
          source.url = url
        rescue GtfsReader::Config::SourceDefinitionError
          nil
        end.not_to change(source, :url)
      end
    end
  end

  describe '#path=' do
    it { expect { source.path = path }.to change(source, :path).from(nil).to(path) }

    it 'accepts a Pathname' do
      source.path = Pathname(path)
      expect(source.path).to eq path
    end

    context 'when a url has already been given' do
      before { source.url = url }

      it { expect { source.path = path }.to raise_error GtfsReader::Config::SourceDefinitionError, /already has a url/ }
    end
  end

  describe '#location' do
    it 'is the url, when given' do
      source.url = url
      expect(source.location).to eq url
    end

    it 'is the path, when given' do
      source.path = path
      expect(source.location).to eq path
    end
  end

  describe '#before' do
    it { expect { source.before { nil } }.to change(source, :before_callback).from(nil).to(a_kind_of(Proc)) }
    it { expect { source.before }.to raise_error ArgumentError, 'no block given' }
  end

  describe '#feed_definition=' do
    let(:definition) { GtfsReader::Config::FeedDefinition.new { |feed| feed.file(:drivers) } }

    it 'replaces the definition' do
      source.feed_definition = definition
      expect(source.feed_definition).to be definition
    end

    it 'refuses a definition without the files which have handlers' do
      source.on(:stops) { nil }
      expect { source.feed_definition = definition }
        .to raise_error GtfsReader::Config::SourceDefinitionError, /not in the feed definition: stops/
    end

    it 'allows handlers for files in the new definition' do
      source.feed_definition = definition
      expect { source.on(:drivers) { nil } }.not_to raise_error
    end
  end

  describe '#on' do
    it 'defines a row handler for the file' do
      callback = proc {}
      source.on(:stops, &callback)
      expect(source.handler(:stops)).to eq GtfsReader::Handlers::RowHandler.new(callback:, format: :hash, parse: true)
    end

    it 'accepts options' do
      source.on(:stops, as: :array, parse: false) { nil }
      expect(source.handler(:stops)).to have_attributes(format: :array, parse: false)
    end

    it 'replaces an earlier handler' do
      source.on_batch(:stops) { nil }
      source.on(:stops) { nil }
      expect(source.handler(:stops)).to be_a GtfsReader::Handlers::RowHandler
    end

    it {
      expect do
        source.on(:stpos) do
          nil
        end
      end.to raise_error ArgumentError, ":stpos is not a file in city's feed definition"
    }

    it { expect { source.on(:stops) }.to raise_error ArgumentError, 'no block given' }
    it { expect { source.on(:stops, as: :json) { nil } }.to raise_error ArgumentError, /as: must be one of/ }
  end

  describe '#on_batch' do
    it 'defines a batch handler for the file' do
      source.on_batch(:stops) { nil }
      expect(source.handler(:stops)).to be_a(GtfsReader::Handlers::BatchHandler)
        .and have_attributes(size: described_class::DEFAULT_BATCH_SIZE, format: :array, parse: true)
    end

    it 'accepts options' do
      source.on_batch(:stops, size: 10, as: :hash, parse: false) { nil }
      expect(source.handler(:stops)).to have_attributes(size: 10, format: :hash, parse: false)
    end

    [0, -1, 1.5, nil].each do |size|
      it "refuses a size of #{size.inspect}" do
        expect { source.on_batch(:stops, size:) { nil } }.to raise_error ArgumentError, /size must be a positive/
      end
    end

    it { expect { source.on_batch(:stpos) { nil } }.to raise_error ArgumentError, /:stpos is not a file/ }
    it { expect { source.on_batch(:stops) }.to raise_error ArgumentError, 'no block given' }
  end

  describe '#handlers' do
    before { source.on(:stops) { nil } }

    it { expect(source.handlers.keys).to eq [:stops] }

    it 'cannot be changed' do
      expect { source.handlers[:trips] = nil }.to raise_error FrozenError
    end
  end
end
