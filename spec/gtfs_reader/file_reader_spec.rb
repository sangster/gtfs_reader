# frozen_string_literal: true

RSpec.describe GtfsReader::FileReader do
  subject(:reader) { described_class.new(data, definition, **opts) }

  let(:opts) { {} }
  let(:data) { "ha,hb\n1,1\n2,2\n3,3\n4,4\n" }
  let(:definition) do
    GtfsReader::Config::FileDefinition.new(:test_file).tap do |d|
      d.col :ha, &d.output_map({ one: '1', two: '2' }, :default)
      d.col :hb, required: true
    end
  end

  it { expect(reader.filename).to eq 'test_file.txt' }
  it { expect(reader.definition).to be definition }
  it { expect(reader.col_names).to eq %i[ha hb] }
  it { expect(reader.columns.keys).to eq %i[ha hb] }
  it { expect(reader.columns[:hb]).to be_required }

  describe '#each' do
    it 'yields each row as a hash of parsed values' do
      expect(reader.to_a).to eq [
        { ha: :one, hb: '1' }, { ha: :two, hb: '2' }, { ha: :default, hb: '3' }, { ha: :default, hb: '4' }
      ]
    end

    it 'returns an enumerator without a block' do
      expect(reader.each).to be_an(Enumerator)
    end

    context 'when hash is false' do
      let(:opts) { { hash: false } }

      it { expect(reader.first(2)).to eq [[:one, '1'], [:two, '2']] }
    end

    context 'when parse is false' do
      let(:opts) { { parse: false } }

      it { expect(reader.first).to eq(ha: '1', hb: '1') }
    end

    context 'with a parser which refers to another column' do
      let(:definition) do
        GtfsReader::Config::FileDefinition.new(:test_file).tap do |d|
          d.col(:ha) { |i| hb.to_i.even? ? :even : (i.to_i * 10) }
          d.col :hb
        end
      end

      it { expect(reader.map { |r| r[:ha] }).to eq [10, :even, 30, :even] }
    end
  end

  describe '#shift' do
    it 'returns FileRows, numbered from zero' do
      expect([reader.shift, reader.shift].map(&:line_number)).to eq [0, 1]
    end

    context 'with one row' do
      let(:data) { "ha,hb\n1,1\n" }

      it 'returns nil after the last row' do
        reader.shift
        expect(reader.shift).to be_nil
      end
    end

    context 'with no rows' do
      let(:data) { "ha,hb\n" }

      it { expect(reader.shift).to be_nil }
    end

    context 'with no data at all' do
      let(:data) { '' }

      it { expect(reader.shift).to be_nil }
      it { expect(reader.col_names).to eq [] }
    end
  end

  context 'with columns the definition does not include' do
    let(:data) { "unknown,hb,ha\nx,1,2\n" }

    it 'ignores them' do
      expect(reader.first).to eq(hb: '1', ha: :two)
    end

    it 'orders the columns as they appear in the file' do
      expect(reader.col_names).to eq %i[hb ha]
    end
  end

  context 'with messy headers' do
    let(:data) { " HA , Hb \n1,2\n" }

    it 'normalizes them' do
      expect(reader.first).to eq(ha: :one, hb: '2')
    end
  end

  context 'with quoted fields containing commas and newlines' do
    let(:data) { %(ha,hb\n1,"multi\nline, value"\n) }

    it { expect(reader.first[:hb]).to eq "multi\nline, value" }
  end

  context 'when reading from an IO' do
    let(:data) { StringIO.new("ha,hb\n2,x\n") }

    it { expect(reader.first).to eq(ha: :two, hb: 'x') }
  end

  context 'when validating' do
    let(:opts) { { validate: true } }

    it 'logs the columns found' do
      reader
      expect(log_output.string).to match(/test_file.txt: +hb \[✔\]/).and match(/test_file.txt: +ha \[✔\]/)
    end

    context 'when a required column is missing' do
      let(:data) { "ha,bad_col\n1,1\n" }

      it { expect { reader }.to raise_error(GtfsReader::RequiredColumnsMissing) { |e| expect(e.columns).to eq [:hb] } }

      it 'logs the missing column' do
        expect { reader }.to raise_error(GtfsReader::RequiredColumnsMissing)
        expect(log_output.string).to include('hb [✘]')
      end
    end

    context 'when an optional column is missing' do
      let(:data) { "hb\n1\n" }

      it { expect { reader }.not_to raise_error }
    end
  end

  context 'when a required column is missing, without validating' do
    let(:data) { "ha\n1\n" }

    it { expect(reader.first).to eq(ha: :one) }
  end
end
