# frozen_string_literal: true

RSpec.describe GtfsReader::Config::FileDefinition do
  subject(:definition) { described_class.new(:stops, **opts) }

  let(:opts) { {} }

  it { is_expected.to have_attributes(name: :stops, filename: 'stops.txt', required?: false) }
  it { is_expected.to have_attributes(columns: [], required_columns: [], optional_columns: [], unique_columns: []) }

  it 'yields itself to a block' do
    definition = described_class.new(:stops) { |file| file.col :stop_id }
    expect(definition.column_names).to eq [:stop_id]
  end

  context 'when required' do
    let(:opts) { { required: true } }

    it { is_expected.to be_required }
  end

  describe '#col' do
    it 'creates a column' do
      expect(definition.col(:stop_id)).to be_a(GtfsReader::Config::Column).and have_attributes(name: :stop_id)
    end

    it 'passes options to the column' do
      expect(definition.col(:stop_id, required: true)).to be_required
    end

    it 'returns the existing column when called again' do
      column = definition.col(:stop_id, required: true)
      expect(definition.col(:stop_id)).to be column
    end

    it 'does not change the options of an existing column' do
      definition.col(:stop_id, required: true)
      expect(definition.col(:stop_id, required: false)).to be_required
    end

    it "replaces an existing column's parser when given a block" do
      definition.col(:stop_id)
      definition.col(:stop_id, &:upcase)
      expect(definition[:stop_id].parse('a', nil)).to eq 'A'
    end
  end

  describe '#freeze' do
    before { definition.col :stop_id }

    it 'freezes its columns' do
      expect(definition.freeze[:stop_id]).to be_frozen
    end

    it 'prevents columns being added' do
      definition.freeze
      expect { definition.col :stop_code }.to raise_error FrozenError, /stops.txt/
    end
  end

  describe '#dup' do
    subject(:copy) { definition.dup }

    before { definition.col :stop_id }

    it 'can be changed without changing the original' do
      copy.col :stop_code
      expect(definition.column_names).to eq [:stop_id]
    end

    it "copies the original's columns" do
      expect(copy[:stop_id]).not_to be definition[:stop_id]
    end

    it 'is not frozen, when the original is' do
      expect(definition.freeze.dup).not_to be_frozen
    end
  end

  describe 'column queries' do
    before do
      definition.col :a, required: true
      definition.col :b, unique: true
      definition.col :c, required: true, unique: true
      definition.col :d
    end

    it { expect(definition[:b].name).to eq :b }
    it { expect(definition[:missing]).to be_nil }
    it { expect(definition.column_names).to eq %i[a b c d] }
    it { expect(definition.columns.map(&:name)).to eq %i[a b c d] }
    it { expect(definition.required_columns.map(&:name)).to eq %i[a c] }
    it { expect(definition.optional_columns.map(&:name)).to eq %i[b d] }
    it { expect(definition.unique_columns.map(&:name)).to eq %i[b c] }
  end

  describe '.output_map' do
    subject(:parser) { described_class.output_map({ bus: '3', ferry: '4' }, *default) }

    let(:default) { [] }

    it { expect(parser.call('3')).to eq :bus }
    it { expect(parser.call('4')).to eq :ferry }
    it { expect(parser.call('9')).to be_nil }

    context 'with a default' do
      let(:default) { [:unknown] }

      it { expect(parser.call('4')).to eq :ferry }
      it { expect(parser.call('9')).to eq :unknown }
      it { expect(parser.call(nil)).to eq :unknown }
    end

    context 'with duplicate input values' do
      subject(:parser) { described_class.output_map(a: '1', b: '1') }

      it { expect { parser }.to raise_error GtfsReader::Config::FileDefinitionError, /Duplicate/ }
    end
  end

  describe '#output_map' do
    it 'is the same as the class method' do
      expect(definition.output_map({ yes: '1' }, :no).call('0')).to eq :no
    end
  end
end
