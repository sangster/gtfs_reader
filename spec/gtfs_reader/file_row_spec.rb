# frozen_string_literal: true

RSpec.describe GtfsReader::FileRow do
  subject(:row) { described_class.new(7, headers, data, definition, do_parse) }

  let(:headers) { %i[a b c] }
  let(:data) { { a: '1', b: '2', c: '3', extra: 'x' } }
  let(:do_parse) { true }
  let(:definition) do
    GtfsReader::Config::FileDefinition.new(:test).tap do |d|
      d.col(:a, &:to_i)
      d.col(:b) { |v| v.to_i + a }
      d.col :c
      d.col :d
    end
  end

  it { is_expected.to have_attributes(line_number: 7, headers:) }

  describe '#[]' do
    it { expect(row[:a]).to eq 1 }
    it { expect(row[:c]).to eq '3' }

    it 'lets a parser refer to other columns' do
      expect(row[:b]).to eq 3
    end

    it 'returns the raw value of a column without a definition' do
      expect(row[:extra]).to eq 'x'
    end

    it 'parses each column only once' do
      calls = 0
      definition.col(:c) { |v| (calls += 1) && v }
      2.times { row[:c] }
      expect(calls).to eq 1
    end

    it 'caches falsy parsed values' do
      calls = 0
      definition.col(:c) { |_| (calls += 1) && nil }
      2.times { row[:c] }
      expect(calls).to eq 1
    end

    context 'when parsing is disabled' do
      let(:do_parse) { false }

      it { expect(row[:a]).to eq '1' }
      it { expect(row[:b]).to eq '2' }
    end
  end

  describe 'parser context' do
    it 'gives nil for a defined column missing from the file' do
      definition.col(:c) { d.inspect }
      expect(row[:c]).to eq 'nil'
    end

    it 'raises NoMethodError for an undefined column' do
      definition.col(:c) { not_a_column(1) }
      expect { row[:c] }.to raise_error NoMethodError, /not_a_column/
    end

    it 'raises NameError for an undefined column referenced as a bare name' do
      definition.col(:c) { not_a_column }
      expect { row[:c] }.to raise_error NameError, /not_a_column/
    end

    it 'responds to defined columns' do
      definition.col(:c) { [respond_to?(:a), respond_to?(:d), respond_to?(:nope)] }
      expect(row[:c]).to eq [true, true, false]
    end

    it 'raises ParserRecursionError when a parser refers to its own column' do
      definition.col(:a) { a }
      expect { row[:a] }.to raise_error GtfsReader::ParserRecursionError, /a -> a/
    end

    it 'raises ParserRecursionError when parsers refer to each other' do
      definition.col(:a) { b }
      expect { row[:b] }.to raise_error GtfsReader::ParserRecursionError, /b -> a -> b/
    end

    it 'can parse the row again after a recursion error' do
      definition.col(:a) { b }
      expect { row[:b] }.to raise_error GtfsReader::ParserRecursionError
      expect(row[:c]).to eq '3'
    end
  end

  describe '#col?' do
    it { expect(row.col?(:a)).to be true }
    it { expect(row.col?(:d)).to be false }
  end

  describe '#defined_col?' do
    it { expect(row.defined_col?(:d)).to be true }
    it { expect(row.defined_col?(:extra)).to be false }
  end

  describe '#raw' do
    it { expect(row.raw(:b)).to eq '2' }
  end

  describe '#to_hash' do
    it { expect(row.to_hash).to eq(a: 1, b: 3, c: '3') }
    it { expect(row.to_h).to eq row.to_hash }
  end

  describe '#to_a' do
    it { expect(row.to_a).to eq [1, 3, '3'] }

    it 'returns a new, mutable array' do
      expect { row.to_a << :more }.not_to raise_error
    end
  end
end
