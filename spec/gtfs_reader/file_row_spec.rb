# frozen_string_literal: true

RSpec.describe GtfsReader::FileRow do
  subject(:row) { described_class.new(7, headers, data, definition, parse:) }

  let(:headers) { %i[a b c] }
  let(:data) { { a: '1', b: '2', c: '3', extra: 'x' } }
  let(:parse) { true }
  let(:definition) do
    GtfsReader::Config::FileDefinition.new(:test) do |file|
      file.col(:a, &:to_i)
      file.col(:b) { |v, r| v.to_i + r[:a] }
      file.col :c
      file.col :d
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

    it 'gives nil for a defined column missing from the file' do
      definition.col(:c) { |_, r| r[:d].inspect }
      expect(row[:c]).to eq 'nil'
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
      let(:parse) { false }

      it { expect(row[:a]).to eq '1' }
      it { expect(row[:b]).to eq '2' }
    end

    context 'when a parser refers to its own column' do
      before { definition.col(:a) { |_, r| r[:a] } }

      it { expect { row[:a] }.to raise_error GtfsReader::ParserRecursionError, /a -> a/ }
    end

    context 'when parsers refer to each other' do
      before { definition.col(:a) { |_, r| r[:b] } }

      it { expect { row[:b] }.to raise_error GtfsReader::ParserRecursionError, /b -> a -> b/ }

      it 'can parse the row again after the error' do
        expect { row[:b] }.to raise_error GtfsReader::ParserRecursionError
        expect(row[:c]).to eq '3'
      end
    end

    context 'when a parser raises InvalidValueError' do
      before { definition.col(:c, &GtfsReader::Config::Types::DATE) }

      it 'says where the value is' do
        expect { row[:c] }.to raise_error(GtfsReader::InvalidValueError) do |error|
          expect(error).to have_attributes(filename: 'test.txt', column: :c, line: 7)
          expect(error.message).to eq 'test.txt: invalid c on line 7: "3" is not a YYYYMMDD date'
        end
      end

      it 'says where the value is when read through another column' do
        definition.col(:a) { |_, r| r[:c] }
        expect { row[:a] }.to raise_error(GtfsReader::InvalidValueError) { |e| expect(e.column).to eq :c }
      end
    end
  end

  describe '#col?' do
    it { expect(row.col?(:a)).to be true }
    it { expect(row.col?(:d)).to be false }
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
