# frozen_string_literal: true

RSpec.describe GtfsReader::Config::Sources do
  subject(:sources) { described_class.new }

  it 'defines a source named after the called method' do
    expect { sources.city }.to change { sources[:city] }.from(nil).to(a_kind_of(GtfsReader::Config::Source))
  end

  it 'returns the same source when called again' do
    city = sources.city
    expect(sources.city).to be city
  end

  it 'evaluates the block on the source' do
    sources.city { url 'https://example.com/feed.zip' }
    expect(sources[:city].url).to eq 'https://example.com/feed.zip'
  end

  it 'yields the source to the block' do
    yielded = nil
    sources.city { |src| yielded = src }
    expect(yielded).to be sources[:city]
  end

  it 'can be sent a source name with __send__' do
    expect(sources.__send__(:city)).to be sources[:city]
  end

  describe '#each' do
    before do
      sources.city
      sources.town
    end

    it { expect { |b| sources.each(&b) }.to yield_successive_args([:city, sources[:city]], [:town, sources[:town]]) }
    it { expect(sources.each.to_a.map(&:first)).to eq %i[city town] }
    it { expect(sources.names).to eq %i[city town] }
  end
end
