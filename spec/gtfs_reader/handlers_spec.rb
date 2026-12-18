# frozen_string_literal: true

RSpec.describe GtfsReader::Handlers do
  let(:definition) do
    GtfsReader::Config::FileDefinition.new(:stops) do |file|
      file.col :stop_id
      file.col(:stop_lat, &GtfsReader::Config::Types::FLOAT)
    end
  end
  let(:data) { "stop_id,stop_lat\nA,1.5\nB,2.5\nC,3.5\n" }
  let(:received) { [] }

  def reader(handler)
    GtfsReader::FileReader.new(data, definition, **handler.reader_options)
  end

  describe '.check_format' do
    it { expect(described_class.check_format(:hash)).to eq :hash }

    it {
      expect do
        described_class.check_format(:xml)
      end.to raise_error ArgumentError, 'as: must be one of :hash, :array, not :xml'
    }
  end

  describe GtfsReader::Handlers::RowHandler do
    subject(:handler) { described_class.new(callback: ->(row) { received << row }, format:, parse:) }

    let(:format) { :hash }
    let(:parse) { true }

    it 'gives each row to the callback' do
      handler.call(reader(handler))
      expect(received).to eq [{ stop_id: 'A', stop_lat: 1.5 }, { stop_id: 'B', stop_lat: 2.5 },
                              { stop_id: 'C', stop_lat: 3.5 }]
    end

    context 'with arrays of raw values' do
      let(:format) { :array }
      let(:parse) { false }

      it { expect(handler.reader_options).to eq(parse: false, hash: false) }

      it 'gives each row as an array of raw values' do
        handler.call(reader(handler))
        expect(received.first).to eq %w[A 1.5]
      end
    end
  end

  describe GtfsReader::Handlers::BatchHandler do
    subject(:handler) { described_class.new(callback: ->(batch) { received << batch }, size: 2, format:, parse: true) }

    let(:format) { :array }

    it 'gives the rows to the callback in batches' do
      handler.call(reader(handler))
      expect(received).to eq [
        GtfsReader::Batch.new(file: :stops, rows: [['A', 1.5], ['B', 2.5]], columns: %i[stop_id stop_lat], total: 2),
        GtfsReader::Batch.new(file: :stops, rows: [['C', 3.5]], columns: %i[stop_id stop_lat], total: 3)
      ]
    end

    it 'gives batches their size' do
      handler.call(reader(handler))
      expect(received.map(&:size)).to eq [2, 1]
    end

    it 'gives rows which can be changed' do
      handler.call(reader(handler))
      expect { received.first.rows.first << :extra }.not_to raise_error
    end

    context 'with hashes' do
      let(:format) { :hash }

      it 'gives each row as a hash' do
        handler.call(reader(handler))
        expect(received.first.rows.first).to eq(stop_id: 'A', stop_lat: 1.5)
      end
    end

    context 'with an empty file' do
      let(:data) { "stop_id,stop_lat\n" }

      it 'does not call the callback' do
        handler.call(reader(handler))
        expect(received).to be_empty
      end
    end
  end
end
