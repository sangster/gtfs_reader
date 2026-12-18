# frozen_string_literal: true

RSpec.describe GtfsReader::Config::Source do
  subject(:source) { described_class.new(:city) }

  let(:url) { 'https://example.com/feed.zip' }
  let(:path) { '/tmp/feed.zip' }

  it { is_expected.to have_attributes(name: :city, title: nil, url: nil, path: nil, location: nil, before: nil) }
  it { expect(source.feed_definition).to be GtfsReader::Config::Defaults::FEED_DEFINITION }
  it { expect(source.handlers).to be_a GtfsReader::FeedHandler }

  describe '#title' do
    it { expect { source.title('City Transit') }.to change(source, :title).from(nil).to('City Transit') }
  end

  describe '#url' do
    it { expect { source.url(url) }.to change(source, :url).from(nil).to(url) }

    context 'when a path has already been given' do
      before { source.path(path) }

      it { expect { source.url(url) }.to raise_error GtfsReader::Config::SourceDefinitionError }

      it 'does not set the url' do
        expect { source.url(url) rescue nil }.not_to change(source, :url) # rubocop:disable Style/RescueModifier
      end
    end
  end

  describe '#path' do
    it { expect { source.path(path) }.to change(source, :path).from(nil).to(path) }

    context 'when a url has already been given' do
      before { source.url(url) }

      it { expect { source.path(path) }.to raise_error GtfsReader::Config::SourceDefinitionError }
    end
  end

  describe '#location' do
    it 'is the url, when given' do
      source.url(url)
      expect(source.location).to eq url
    end

    it 'is the path, when given' do
      source.path(path)
      expect(source.location).to eq path
    end
  end

  describe '#before' do
    it { expect { source.before { nil } }.to change(source, :before).from(nil).to(a_kind_of(Proc)) }
  end

  describe '#feed_definition' do
    it 'replaces the definition with a new one built by the block' do
      source.feed_definition { file(:drivers) { col :name } }

      expect(source.feed_definition.files.map(&:name)).to eq [:drivers]
    end

    it 'yields the new definition' do
      expect { |b| source.feed_definition(&b) }.to yield_with_args(GtfsReader::Config::FeedDefinition)
    end

    it 'does not modify the default definition' do
      source.feed_definition { file(:drivers) { nil } }
      expect(GtfsReader::Config::Defaults::FEED_DEFINITION.file(:drivers)).to be_nil
    end
  end

  describe '#handlers' do
    it 'creates a FeedHandler' do
      source.handlers { stops { nil } }
      expect(source.handlers).to be_a(GtfsReader::FeedHandler).and be_handler(:stops)
    end

    it 'creates a BulkFeedHandler when given a bulk size' do
      source.handlers(bulk: 10) { stops { bulk { nil } } }
      expect(source.handlers).to be_a(GtfsReader::BulkFeedHandler).and have_attributes(bulk_size: 10)
    end

    it 'passes arguments to the block' do
      expect { |b| source.handlers(:a, :b, &b) }.to yield_with_args(:a, :b)
    end

    it 'passes arguments to the block of a bulk handler' do
      expect { |b| source.handlers(:a, bulk: 5, &b) }.to yield_with_args(:a)
    end
  end
end
