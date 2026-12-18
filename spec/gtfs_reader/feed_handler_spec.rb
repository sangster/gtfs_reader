# frozen_string_literal: true

RSpec.describe GtfsReader::FeedHandler do
  subject(:handler) { described_class.new([collected]) { |list| stops { |row| list << row } } }

  let(:collected) { [] }

  it { is_expected.to be_handler(:stops) }
  it { is_expected.not_to be_handler(:routes) }

  describe '#handle_file' do
    it 'passes each row to the handler' do
      handler.handle_file(:stops, %i[a b c])
      expect(collected).to eq %i[a b c]
    end

    it 'ignores files without a handler' do
      expect(handler.handle_file(:routes, %i[a b c])).to be_nil
    end
  end

  it 'allows Kernel methods inside handler blocks' do
    handler = described_class.new { stops { |row| format('%s', row) } }
    expect { handler.handle_file(:stops, [1]) }.not_to raise_error
  end
end
