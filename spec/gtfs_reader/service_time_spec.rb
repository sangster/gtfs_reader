# frozen_string_literal: true

RSpec.describe GtfsReader::ServiceTime do
  subject(:time) { described_class.parse('25:30:15') }

  it { is_expected.to have_attributes(seconds: 91_815, hours: 25, minutes: 30, seconds_past_minute: 15) }
  it { is_expected.to be_frozen }
  it { expect(time.to_s).to eq '25:30:15' }
  it { expect(time.to_i).to eq 91_815 }
  it { expect(time.inspect).to eq '#<GtfsReader::ServiceTime 25:30:15>' }

  describe '.parse' do
    it { expect(described_class.parse('8:05:00')).to eq described_class.new(seconds: 29_100) }
    it { expect(described_class.parse(' 08:05:00 ').to_s).to eq '08:05:00' }
    it { expect(described_class.parse('0:00:00').seconds).to eq 0 }

    ['8:5:00', '08:60:00', '08:00', 'noon', '', nil, '-1:00:00'].each do |value|
      it "rejects #{value.inspect}" do
        expect { described_class.parse(value) }.to raise_error ArgumentError, /not a GTFS time/
      end
    end
  end

  describe 'comparison' do
    let(:earlier) { described_class.parse('23:59:59') }

    it { expect(time).to be > earlier }
    it { expect([time, earlier].min).to be earlier }
    it { expect(time).to eq described_class.parse('25:30:15') }
    it { expect(time <=> 91_815).to be_nil }
  end
end
