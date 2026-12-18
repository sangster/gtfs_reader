# frozen_string_literal: true

RSpec.describe GtfsReader::Config::Types do
  shared_examples 'a type' do |valid, invalid, description|
    valid.each do |input, output|
      it("parses #{input.inspect}") { expect(type.call(input)).to eq output }
    end

    ['', '  ', nil].each do |input|
      it("parses #{input.inspect} as nil") { expect(type.call(input)).to be_nil }
    end

    invalid.each do |input|
      it "rejects #{input.inspect}" do
        expect do
          type.call(input)
        end.to raise_error GtfsReader::InvalidValueError, "#{input.inspect} is not #{description}"
      end
    end
  end

  describe 'INTEGER' do
    let(:type) { described_class::INTEGER }

    it_behaves_like 'a type', { '42' => 42, ' -7 ' => -7, '010' => 10 }, %w[1.5 x 0x1A], 'an integer'
  end

  describe 'FLOAT' do
    let(:type) { described_class::FLOAT }

    it_behaves_like 'a type', { '44.6488' => 44.6488, '-63' => -63.0, '1e3' => 1000.0 }, %w[north 1,5], 'a number'
  end

  describe 'DECIMAL' do
    let(:type) { described_class::DECIMAL }

    it_behaves_like 'a type', { '2.75' => BigDecimal('2.75'), '0' => BigDecimal('0') }, %w[free], 'a number'

    it('is exact') { expect(type.call('0.1') + type.call('0.2')).to eq BigDecimal('0.3') }
  end

  describe 'DATE' do
    let(:type) { described_class::DATE }

    it_behaves_like 'a type', { '20260427' => Date.new(2026, 4, 27) },
                    %w[2026-04-27 20261340 2026427 tomorrow], 'a YYYYMMDD date'
  end

  describe 'TIME' do
    let(:type) { described_class::TIME }

    it_behaves_like 'a type', { '25:30:00' => GtfsReader::ServiceTime.new(seconds: 91_800) },
                    %w[8pm 08:00], 'an H:MM:SS time'
  end
end
