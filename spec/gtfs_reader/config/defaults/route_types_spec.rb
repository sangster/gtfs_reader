# frozen_string_literal: true

RSpec.describe GtfsReader::Config::Defaults::RouteTypes do
  describe '.parse' do
    context 'with basic types' do
      {
        '0' => :tram, '1' => :subway, '2' => :rail, '3' => :bus, '4' => :ferry, '5' => :cable_car,
        '6' => :gondola, '7' => :funicular, '11' => :trolleybus, '12' => :monorail
      }.each do |value, expected|
        it("parses #{value} as #{expected}") { expect(described_class.parse(value)).to eq expected }
      end
    end

    {
      '100' => :rail, '101' => :rail, '109' => :rail, '200' => :bus, '202' => :bus, '300' => :rail,
      '400' => :subway, '401' => :subway, '402' => :subway, '405' => :monorail, '500' => :subway,
      '600' => :subway, '700' => :bus, '702' => :bus, '715' => :bus, '800' => :trolleybus, '900' => :tram,
      '1000' => :ferry, '1100' => :air, '1200' => :ferry, '1300' => :gondola, '1307' => :gondola,
      '1400' => :funicular, '1500' => :taxi, '1507' => :taxi, '1700' => :miscellaneous,
      '1702' => :miscellaneous
    }.each do |value, expected|
      it("maps extended type #{value} to #{expected}") { expect(described_class.parse(value)).to eq expected }
    end

    ['', nil, '8', '99', '1800', 'bus', '-1', '3.5'].each do |value|
      it("parses #{value.inspect} as unknown") { expect(described_class.parse(value)).to eq :unknown }
    end

    it 'ignores surrounding whitespace' do
      expect(described_class.parse(' 3 ')).to eq :bus
    end

    it 'treats leading zeros as decimal, not octal' do
      expect(described_class.parse('011')).to eq :trolleybus
    end
  end
end
