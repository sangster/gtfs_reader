# frozen_string_literal: true

RSpec.describe GtfsReader::Config::Column do
  subject(:column) { described_class.new(:stop_id, **opts) }

  let(:opts) { {} }
  let(:row) { instance_double(GtfsReader::FileRow) }

  it { is_expected.to have_attributes(name: :stop_id, required?: false, unique?: false, parser?: false) }
  it { expect(column.parse('input', row)).to eq 'input' }
  it { expect(column.to_s).to eq '[stop_id]' }

  context 'when required and unique' do
    let(:opts) { { required: true, unique: true } }

    it { is_expected.to have_attributes(required?: true, unique?: true) }
    it { expect(column.to_s).to eq '[stop_id: required, unique]' }
  end

  context 'with unrecognized options' do
    let(:opts) { { optional: true, note: 'hi' } }

    it 'keeps them' do
      expect(column.options).to include(optional: true, note: 'hi')
    end

    it { expect(column.to_s).to eq '[stop_id: optional, note=hi]' }
  end

  context 'with a parser block' do
    subject(:column) { described_class.new(:count) { |v| v.to_i * 2 } }

    it { is_expected.to be_parser }
    it { expect(column.parse('21', row)).to eq 42 }
    it { expect(column.to_s).to eq '[count: has_parser]' }
  end

  context 'with a parser block which takes the row' do
    subject(:column) { described_class.new(:count) { |v, r| "#{v}:#{r[:other]}" } }

    let(:row) { { other: 'x' } }

    it { expect(column.parse('1', row)).to eq '1:x' }
  end

  context 'with a one-argument lambda' do
    subject(:column) { described_class.new(:count, &->(v) { v * 2 }) }

    it 'gives it only the value' do
      expect(column.parse('ab', row)).to eq 'abab'
    end
  end

  context 'with a Symbol#to_proc parser' do
    subject(:column) { described_class.new(:name, &:upcase) }

    it 'gives it only the value' do
      expect(column.parse('abc', row)).to eq 'ABC'
    end
  end

  context 'with a two-argument lambda' do
    subject(:column) { described_class.new(:count, &->(v, r) { [v, r] }) }

    it { expect(column.parse('a', row)).to eq ['a', row] }
  end

  describe '#parser=' do
    it 'replaces the parser' do
      column.parser = :downcase.to_proc
      expect(column.parse('ABC', row)).to eq 'abc'
    end
  end

  describe '#freeze' do
    it 'freezes the options' do
      expect(column.freeze.options).to be_frozen
    end

    it 'prevents the parser from being replaced' do
      column.freeze
      expect { column.parser = :upcase.to_proc }.to raise_error FrozenError
    end
  end

  describe '#dup' do
    it 'copies the options' do
      copy = column.dup
      copy.options[:note] = 'copy'
      expect(column.options).not_to include(:note)
    end
  end
end
