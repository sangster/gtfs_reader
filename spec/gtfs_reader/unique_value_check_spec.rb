# frozen_string_literal: true

RSpec.describe GtfsReader::UniqueValueCheck do
  subject(:check) { described_class.new('stops.txt', %i[stop_id code], mode) }

  let(:mode) { :raise }

  describe '.enabled?' do
    it { expect([nil, false].map { |m| described_class.enabled?(m) }).to eq [false, false] }
    it { expect(%i[warn raise].map { |m| described_class.enabled?(m) }).to eq [true, true] }
    it { expect { described_class.enabled?(true) }.to raise_error ArgumentError, /check_unique/ }
    it { expect { described_class.enabled?(:loud) }.to raise_error ArgumentError, /:loud/ }
  end

  it { expect { described_class.new('a.txt', [:id], false) }.to raise_error ArgumentError }

  describe '#check' do
    it 'accepts distinct values' do
      expect do
        check.check({ stop_id: 'A', code: '1' }, 2)
        check.check({ stop_id: 'B', code: '2' }, 3)
      end.not_to raise_error
    end

    it 'checks each column separately' do
      expect do
        check.check({ stop_id: 'A', code: 'A' }, 2)
        check.check({ stop_id: 'B', code: 'B' }, 3)
      end.not_to raise_error
    end

    it 'ignores empty and missing values' do
      expect do
        check.check({ stop_id: 'A', code: '' }, 2)
        check.check({ stop_id: 'B', code: '' }, 3)
        check.check({ stop_id: 'C' }, 4)
        check.check({ stop_id: 'D', code: nil }, 5)
      end.not_to raise_error
    end

    context 'with :raise mode' do
      it 'raises DuplicateValueError on a repeated value' do
        check.check({ stop_id: 'A' }, 2)
        check.check({ stop_id: 'B' }, 3)
        expect { check.check({ stop_id: 'A' }, 7) }.to raise_error(GtfsReader::DuplicateValueError) { |e|
          expect(e).to have_attributes(filename: 'stops.txt', column: :stop_id, value: 'A', line: 7, first_line: 2)
        }
      end
    end

    context 'with :warn mode' do
      let(:mode) { :warn }

      it 'logs each repeated value' do
        %w[A A A].each_with_index { |id, i| check.check({ stop_id: id }, i + 2) }
        expect(log_output.string.scan(/WARN.*duplicate stop_id "A"/).size).to eq 2
        expect(log_output.string).to include('on line 3 (first seen on line 2)', 'on line 4 (first seen on line 2)')
      end
    end
  end
end
