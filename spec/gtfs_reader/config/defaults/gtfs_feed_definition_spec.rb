# frozen_string_literal: true

RSpec.describe 'GtfsReader::Config::Defaults::FEED_DEFINITION' do
  subject(:feed) { GtfsReader::Config::Defaults::FEED_DEFINITION }

  # Parse a single CSV row using the default definition of the given file.
  def parse(file, csv)
    GtfsReader::FileReader.new(csv, feed[file]).first
  end

  it 'defines every CSV file in the GTFS reference' do
    expect(feed.files.map(&:name)).to eq %i[
      agency stops routes trips stop_times calendar calendar_dates fare_attributes fare_rules timeframes
      rider_categories fare_media fare_products fare_leg_rules fare_leg_join_rules fare_transfer_rules areas
      stop_areas networks route_networks shapes frequencies transfers pathways levels location_groups
      location_group_stops booking_rules notices notice_assignments trip_segments translations feed_info
      attributions licenses
    ]
  end

  it { is_expected.to be_frozen }

  it 'is frozen throughout' do
    expect([feed[:stops], feed[:stops][:stop_id]]).to all be_frozen
  end

  it 'requires only the files the reference always requires' do
    expect(feed.required_files.map(&:name)).to eq %i[agency routes trips stop_times]
  end

  it 'requires only the columns the reference always requires' do
    required = feed.files.to_h { |f| [f.name, f.required_columns.map(&:name)] }
    expect(required).to include(
      agency: %i[agency_name agency_url agency_timezone],
      stops: %i[stop_id],
      stop_times: %i[trip_id stop_sequence],
      calendar: %i[service_id monday tuesday wednesday thursday friday saturday sunday start_date end_date],
      transfers: %i[transfer_type],
      attributions: %i[organization_name],
      licenses: []
    )
  end

  it 'marks single-column primary keys as unique' do
    unique = feed.files.to_h { |f| [f.name, f.unique_columns.map(&:name)] }.reject { |_, cols| cols.empty? }
    expect(unique).to eq(
      agency: [:agency_id], stops: [:stop_id], routes: [:route_id], trips: [:trip_id], calendar: [:service_id],
      fare_attributes: [:fare_id], rider_categories: [:rider_category_id], fare_media: [:fare_media_id],
      areas: [:area_id], networks: [:network_id], route_networks: [:route_id], pathways: [:pathway_id],
      levels: [:level_id], location_groups: [:location_group_id], booking_rules: [:booking_rule_id],
      notices: [:notice_id], trip_segments: [:trip_segment_id], attributions: [:attribution_id],
      licenses: [:licensed_table_name]
    )
  end

  it 'does not define the nonstandard trip_long_name column' do
    expect(feed[:trips][:trip_long_name]).to be_nil
  end

  it 'treats calendar.txt as optional, since calendar_dates.txt may be used instead' do
    expect(feed[:calendar]).not_to be_required
  end

  it 'treats route names as optional, since either may be given' do
    expect(feed[:routes].required_columns.map(&:name)).to eq %i[route_id route_type]
  end

  describe 'stops.txt' do
    it 'parses location_type' do
      types = %w[0 1 2 3 4].map { |t| parse(:stops, "location_type\n#{t}")[:location_type] }
      expect(types).to eq %i[stop station entrance generic_node boarding_area]
    end

    {
      ['', '1'] => :some_vehicles,
      ['', '2'] => :no_vehicles,
      ['', ''] => :unknown,
      %w[PARENT 1] => :yes,
      %w[PARENT 2] => :no,
      ['PARENT', ''] => :inherit
    }.each do |(parent, value), expected|
      it "parses wheelchair_boarding #{value.inspect} with parent_station #{parent.inspect} as #{expected}" do
        row = parse(:stops, "parent_station,wheelchair_boarding\n#{parent},#{value}")
        expect(row[:wheelchair_boarding]).to eq expected
      end
    end

    it 'parses wheelchair_boarding when the file has no parent_station column' do
      expect(parse(:stops, "wheelchair_boarding\n1")[:wheelchair_boarding]).to eq :some_vehicles
    end
  end

  describe 'agency.txt' do
    it 'parses cemv_support' do
      values = ['1', '2', '0', ''].map { |v| parse(:agency, "cemv_support,agency_id\n#{v},a")[:cemv_support] }
      expect(values).to eq %i[supported not_supported unknown unknown]
    end
  end

  describe 'stops.txt (stop_access)' do
    it { expect(parse(:stops, "stop_access\n0")[:stop_access]).to eq :via_station }
    it { expect(parse(:stops, "stop_access\n1")[:stop_access]).to eq :from_street }
    it { expect(parse(:stops, "stop_access,stop_id\n,a")[:stop_access]).to be_nil }
  end

  describe 'routes.txt' do
    it 'parses route_type, including extended types' do
      expect(parse(:routes, "route_type\n3")[:route_type]).to eq :bus
      expect(parse(:routes, "route_type\n702")[:route_type]).to eq :bus
    end

    %i[continuous_pickup continuous_drop_off].each do |column|
      it "parses #{column}" do
        values = ['0', '1', '2', '3', ''].map { |v| parse(:routes, "#{column},route_id\n#{v},a")[column] }
        expect(values).to eq %i[continuous none phone_agency coordinate_with_driver none]
      end
    end
  end

  describe 'trips.txt' do
    it { expect(parse(:trips, "direction_id\n0")[:direction_id]).to eq :primary }
    it { expect(parse(:trips, "direction_id\n1")[:direction_id]).to eq :opposite }
    it { expect(parse(:trips, "wheelchair_accessible\n1")[:wheelchair_accessible]).to eq :yes }
    it { expect(parse(:trips, "bikes_allowed\n2")[:bikes_allowed]).to eq :no }
    it { expect(parse(:trips, "bikes_allowed,trip_id\n,a")[:bikes_allowed]).to eq :unknown }
    it { expect(parse(:trips, "cars_allowed\n1")[:cars_allowed]).to eq :yes }
  end

  describe 'stop_times.txt' do
    it { expect(parse(:stop_times, "pickup_type,trip_id\n,a")[:pickup_type]).to eq :regular }
    it { expect(parse(:stop_times, "pickup_type\n0")[:pickup_type]).to eq :regular }
    it { expect(parse(:stop_times, "drop_off_type\n3")[:drop_off_type]).to eq :coordinate_with_driver }
    it { expect(parse(:stop_times, "continuous_pickup\n0")[:continuous_pickup]).to eq :continuous }

    it 'parses timepoint, treating an empty value as exact' do
      values = ['0', '1', ''].map { |v| parse(:stop_times, "timepoint,trip_id\n#{v},a")[:timepoint] }
      expect(values).to eq %i[approximate exact exact]
    end
  end

  describe 'calendar.txt' do
    it { expect(parse(:calendar, "monday,sunday\n1,0")).to eq(monday: :yes, sunday: :no) }
  end

  describe 'calendar_dates.txt' do
    it { expect(parse(:calendar_dates, "exception_type\n1")[:exception_type]).to eq :added }
    it { expect(parse(:calendar_dates, "exception_type\n2")[:exception_type]).to eq :removed }
  end

  describe 'fare_attributes.txt' do
    it { expect(parse(:fare_attributes, "payment_method\n0")[:payment_method]).to eq :on_board }
    it { expect(parse(:fare_attributes, "payment_method\n1")[:payment_method]).to eq :before }

    it 'parses transfers' do
      values = ['0', '1', '2', ''].map { |v| parse(:fare_attributes, "transfers,price\n#{v},1")[:transfers] }
      expect(values).to eq %i[none once twice unlimited]
    end
  end

  describe 'frequencies.txt' do
    it { expect(parse(:frequencies, "exact_times,trip_id\n1,a")[:exact_times]).to eq :exact }
    it { expect(parse(:frequencies, "exact_times,trip_id\n0,a")[:exact_times]).to eq :inexact }
  end

  describe 'transfers.txt' do
    it 'parses transfer_type' do
      values = %w[0 1 2 3 4 5].map { |v| parse(:transfers, "transfer_type\n#{v}")[:transfer_type] }
      expect(values).to eq %i[recommended timed_transfer minimum_time_required impossible in_seat in_seat_not_allowed]
    end
  end

  describe 'Fares v2' do
    it { expect(parse(:rider_categories, "is_default_fare_category\n1")[:is_default_fare_category]).to eq :yes }

    it 'parses an empty is_default_fare_category as :no' do
      row = parse(:rider_categories, "is_default_fare_category,rider_category_id\n,a")
      expect(row[:is_default_fare_category]).to eq :no
    end

    it 'parses fare_media_type' do
      values = %w[0 1 2 3 4].map { |v| parse(:fare_media, "fare_media_type\n#{v}")[:fare_media_type] }
      expect(values).to eq %i[none paper_ticket transit_card cemv mobile_app]
    end

    it 'parses duration_limit_type' do
      values = %w[0 1 2 3].map { |v| parse(:fare_transfer_rules, "duration_limit_type\n#{v}")[:duration_limit_type] }
      expect(values).to eq %i[departure_to_arrival departure_to_departure arrival_to_departure arrival_to_arrival]
    end

    it 'parses fare_transfer_type' do
      values = %w[0 1 2].map { |v| parse(:fare_transfer_rules, "fare_transfer_type\n#{v}")[:fare_transfer_type] }
      expect(values).to eq %i[from_leg_plus_transfer from_leg_plus_transfer_plus_to_leg transfer_only]
    end
  end

  describe 'pathways.txt' do
    it 'parses pathway_mode' do
      values = %w[1 2 3 4 5 6 7].map { |v| parse(:pathways, "pathway_mode\n#{v}")[:pathway_mode] }
      expect(values).to eq %i[walkway stairs moving_sidewalk escalator elevator fare_gate exit_gate]
    end

    it { expect(parse(:pathways, "is_bidirectional\n0")[:is_bidirectional]).to eq :unidirectional }
    it { expect(parse(:pathways, "is_bidirectional\n1")[:is_bidirectional]).to eq :bidirectional }
  end

  describe 'booking_rules.txt' do
    it 'parses booking_type' do
      values = %w[0 1 2].map { |v| parse(:booking_rules, "booking_type\n#{v}")[:booking_type] }
      expect(values).to eq %i[real_time same_day prior_days]
    end
  end

  describe 'attributions.txt' do
    it 'parses the role columns' do
      row = parse(:attributions, "is_producer,is_operator,is_authority\n1,0,")
      expect(row).to eq(is_producer: :yes, is_operator: :no, is_authority: :no)
    end
  end

  describe 'typed values' do
    it 'parses integers' do
      row = parse(:stop_times, "stop_sequence,trip_id\n12,a")
      expect(row[:stop_sequence]).to eq 12
    end

    it 'parses floats' do
      row = parse(:stops, "stop_lat,stop_lon\n44.6488,-63.5752")
      expect(row).to eq(stop_lat: 44.6488, stop_lon: -63.5752)
    end

    it 'parses currency amounts as BigDecimal' do
      expect(parse(:fare_attributes, "price\n2.75")[:price]).to eq BigDecimal('2.75')
    end

    it 'parses dates' do
      expect(parse(:calendar_dates, "date\n20260427")[:date]).to eq Date.new(2026, 4, 27)
    end

    it 'parses times, including those past midnight' do
      row = parse(:stop_times, "arrival_time,departure_time\n8:05:00,25:30:00")
      expect([row[:arrival_time].to_s, row[:departure_time].to_s]).to eq %w[08:05:00 25:30:00]
    end

    it 'parses empty values as nil' do
      expect(parse(:stops, "stop_lat,stop_id\n,a")[:stop_lat]).to be_nil
    end

    it 'raises InvalidValueError for an invalid value' do
      expect { parse(:stops, "stop_lat\nnorth") }
        .to raise_error GtfsReader::InvalidValueError, 'stops.txt: invalid stop_lat on line 2: "north" is not a number'
    end
  end
end
