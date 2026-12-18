# frozen_string_literal: true

RSpec.describe GtfsReader::Config::Column do
  subject(:column) { described_class.new(:stop_id, **opts) }

  let(:opts) { {} }

  it { is_expected.to have_attributes(name: :stop_id, required?: false, unique?: false, parser?: false) }
  it { expect(column.parser.call('input')).to eq 'input' }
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
    it { expect(column.parser.call('21')).to eq 42 }
    it { expect(column.to_s).to eq '[count: has_parser]' }
  end

  describe '#parser' do
    it 'replaces the parser when given a block' do
      column.parser(&:upcase)
      expect(column.parser.call('abc')).to eq 'ABC'
    end

    it 'keeps the parser when not given a block' do
      expect(column.parser).to be described_class::IDENTITY_PARSER
    end
  end
end
