# frozen_string_literal: true

RSpec.describe GtfsReader::BulkFeedHandler do
  subject(:handler) do
    described_class.new(bulk_size, [calls]) do |log|
      stops do
        before { log << [:before] }

        bulk { |values, count, total, columns| log << [:bulk, values, count, total, columns] }
      end
    end
  end

  let(:bulk_size) { 2 }
  let(:calls) { [] }
  let(:reader) do
    definition = GtfsReader::Config::FileDefinition.new(:stops).tap { |d| d.col(:id) && d.col(:name) }
    GtfsReader::FileReader.new("id,name\n1,a\n2,b\n3,c\n", definition, hash: false)
  end

  it { is_expected.to have_attributes(bulk_size: 2) }
  it { is_expected.to be_handler(:stops) }
  it { is_expected.not_to be_handler(:routes) }
  it { expect(handler.callback?(:bulk, :stops)).to be true }
  it { expect(handler.callback?(:read, :stops)).to be false }
  it { expect(handler.callback?(:bulk, :routes)).to be false }

  describe '#handle_file' do
    it 'calls before, then bulk with each batch of rows' do
      handler.handle_file(:stops, reader)
      expect(calls).to eq [
        [:before],
        [:bulk, [%w[1 a], %w[2 b]], 2, 2, %i[id name]],
        [:bulk, [%w[3 c]], 1, 3, %i[id name]]
      ]
    end

    context 'when the rows divide evenly into batches' do
      let(:bulk_size) { 3 }

      it 'does not call bulk with an empty batch' do
        handler.handle_file(:stops, reader)
        expect(calls.count { |c| c.first == :bulk }).to eq 1
      end
    end

    context 'with a read callback' do
      subject(:handler) do
        described_class.new(10, [calls]) do |log|
          stops do
            read { |row| row.join('-') }
            bulk { |values, *| log.concat(values) }
          end
        end
      end

      it 'adds the value returned by read to the batch' do
        handler.handle_file(:stops, reader)
        expect(calls).to eq %w[1-a 2-b 3-c]
      end
    end

    it 'warns about files without a handler' do
      expect(handler.handle_file(:routes, reader)).to be_nil
      expect(log_output.string).to include('No handler registered for routes.txt')
    end
  end

  it 'raises HandlerMissingError when a file has no bulk callback' do
    expect { described_class.new(5) { stops { before { nil } } } }
      .to raise_error GtfsReader::HandlerMissingError, /stops/
  end

  it 'raises ArgumentError for a non-positive bulk size' do
    expect { described_class.new(0) { nil } }.to raise_error ArgumentError
  end
end
