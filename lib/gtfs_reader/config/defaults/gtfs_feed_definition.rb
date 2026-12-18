# frozen_string_literal: true

require_relative '../feed_definition'
require_relative 'route_types'
require_relative '../types'

module GtfsReader
  module Config
    # Built-in configuration.
    module Defaults
      # A {FeedDefinition} matching the GTFS Schedule reference, revised April
      # 27, 2026. It defines every CSV file in the reference; the one non-CSV
      # file, +locations.geojson+, is not read.
      #
      # Only files and columns the reference always requires are marked
      # +required+. Those it requires only in some circumstances ("conditionally
      # required") are optional, so feeds which legitimately omit them can still
      # be read.
      #
      # Columns which are a file's primary key are marked +unique+. This is only
      # checked if the +check_unique+ setting is enabled. Composite primary keys
      # (like +trip_id+ and +stop_sequence+ in +stop_times.txt+) are not marked,
      # or checked.
      #
      # Values are parsed to the reference's types: enumerated values to
      # symbols, numbers to +Integer+ or +Float+ (or +BigDecimal+, for currency
      # amounts), dates to +Date+, and times to {ServiceTime}. Empty values
      # become +nil+. Enumerated values the reference doesn't define become
      # +nil+, unless the reference gives an empty value a meaning, in which
      # case they share that meaning.
      #
      # This definition is shared by every {Source} that doesn't define its own,
      # so it's frozen. Use {FeedDefinition#customize} to make a changed copy.
      #
      # You can use this definition in most cases. A custom definition is only
      # needed to read a feed that differs from the reference in some critical
      # way (remember that these feeds are not always created by
      # technically-proficient people).
      #
      # @see https://gtfs.org/documentation/schedule/reference/
      FEED_DEFINITION = FeedDefinition.new do |feed|
        feed.file :agency, required: true do |file|
          file.col :agency_id, unique: true
          file.col :agency_name,     required: true
          file.col :agency_url,      required: true
          file.col :agency_timezone, required: true
          file.col :agency_lang
          file.col :agency_phone
          file.col :agency_fare_url
          file.col :agency_email
          file.col :cemv_support, &file.output_map({ supported: '1', not_supported: '2' }, :unknown)
        end

        feed.file :stops do |file|
          file.col :stop_id, required: true, unique: true
          file.col :stop_code
          file.col :stop_name
          file.col :tts_stop_name
          file.col :stop_desc
          file.col :stop_lat, &Types::FLOAT
          file.col :stop_lon, &Types::FLOAT
          file.col :zone_id
          file.col :stop_url
          file.col :location_type,
                   &file.output_map({
                                      station: '1',
                                      entrance: '2',
                                      generic_node: '3',
                                      boarding_area: '4'
                                    }, :stop)
          file.col :parent_station
          file.col :stop_timezone

          # The meaning depends on whether this is a parentless stop, or a child
          # stop or station entrance.
          file.col :wheelchair_boarding do |val, row|
            if row[:parent_station].to_s.empty?
              case val
              when '2' then :no_vehicles
              when '1' then :some_vehicles
              else :unknown
              end
            else
              case val
              when '2' then :no
              when '1' then :yes
              else :inherit
              end
            end
          end

          file.col :level_id
          file.col :platform_code
          file.col :stop_access, &file.output_map(via_station: '0', from_street: '1')
        end

        feed.file :routes, required: true do |file|
          file.col :route_id, required: true, unique: true
          file.col :agency_id
          file.col :route_short_name
          file.col :route_long_name
          file.col :route_desc
          file.col(:route_type, required: true) { |value| RouteTypes.parse(value) }
          file.col :route_url
          file.col :route_color
          file.col :route_text_color
          file.col :route_sort_order, &Types::INTEGER
          file.col :continuous_pickup,
                   &file.output_map({
                                      continuous: '0',
                                      none: '1',
                                      phone_agency: '2',
                                      coordinate_with_driver: '3'
                                    }, :none)
          file.col :continuous_drop_off,
                   &file.output_map({
                                      continuous: '0',
                                      none: '1',
                                      phone_agency: '2',
                                      coordinate_with_driver: '3'
                                    }, :none)
          file.col :network_id
          file.col :cemv_support, &file.output_map({ supported: '1', not_supported: '2' }, :unknown)
        end

        feed.file :trips, required: true do |file|
          file.col :route_id,   required: true
          file.col :service_id, required: true
          file.col :trip_id,    required: true, unique: true
          file.col :trip_headsign
          file.col :trip_short_name
          file.col :direction_id, &file.output_map(primary: '0', opposite: '1')
          file.col :block_id
          file.col :shape_id
          file.col :wheelchair_accessible, &file.output_map({ yes: '1', no: '2' }, :unknown)
          file.col :bikes_allowed,         &file.output_map({ yes: '1', no: '2' }, :unknown)
          file.col :cars_allowed,          &file.output_map({ yes: '1', no: '2' }, :unknown)
          file.col :safe_duration_factor, &Types::FLOAT
          file.col :safe_duration_offset, &Types::FLOAT
        end

        feed.file :stop_times, required: true do |file|
          file.col :trip_id, required: true
          file.col :arrival_time, &Types::TIME
          file.col :departure_time, &Types::TIME
          file.col :stop_id
          file.col :location_group_id
          file.col :location_id
          file.col :stop_sequence, required: true, &Types::INTEGER
          file.col :stop_headsign
          file.col :start_pickup_drop_off_window, &Types::TIME
          file.col :end_pickup_drop_off_window, &Types::TIME
          file.col :pickup_type,
                   &file.output_map({
                                      none: '1',
                                      phone_agency: '2',
                                      coordinate_with_driver: '3'
                                    }, :regular)
          file.col :drop_off_type,
                   &file.output_map({
                                      none: '1',
                                      phone_agency: '2',
                                      coordinate_with_driver: '3'
                                    }, :regular)
          file.col :continuous_pickup,
                   &file.output_map({
                                      continuous: '0',
                                      none: '1',
                                      phone_agency: '2',
                                      coordinate_with_driver: '3'
                                    }, :none)
          file.col :continuous_drop_off,
                   &file.output_map({
                                      continuous: '0',
                                      none: '1',
                                      phone_agency: '2',
                                      coordinate_with_driver: '3'
                                    }, :none)
          file.col :shape_dist_traveled, &Types::FLOAT
          file.col :timepoint, &file.output_map({ approximate: '0', exact: '1' }, :exact)
          file.col :pickup_booking_rule_id
          file.col :drop_off_booking_rule_id
        end

        feed.file :calendar do |file|
          file.col :service_id, required: true, unique: true
          file.col :monday,     required: true, &file.output_map(yes: '1', no: '0')
          file.col :tuesday,    required: true, &file.output_map(yes: '1', no: '0')
          file.col :wednesday,  required: true, &file.output_map(yes: '1', no: '0')
          file.col :thursday,   required: true, &file.output_map(yes: '1', no: '0')
          file.col :friday,     required: true, &file.output_map(yes: '1', no: '0')
          file.col :saturday,   required: true, &file.output_map(yes: '1', no: '0')
          file.col :sunday,     required: true, &file.output_map(yes: '1', no: '0')
          file.col :start_date, required: true, &Types::DATE
          file.col :end_date,   required: true, &Types::DATE
        end

        feed.file :calendar_dates do |file|
          file.col :service_id,     required: true
          file.col :date,           required: true, &Types::DATE
          file.col :exception_type, required: true, &file.output_map(added: '1', removed: '2')
        end

        # Fares v1

        feed.file :fare_attributes do |file|
          file.col :fare_id,        required: true, unique: true
          file.col :price,          required: true, &Types::DECIMAL
          file.col :currency_type,  required: true
          file.col :payment_method, required: true, &file.output_map(on_board: '0', before: '1')
          file.col :transfers,      required: true, &file.output_map({ none: '0', once: '1', twice: '2' }, :unlimited)
          file.col :agency_id
          file.col :transfer_duration, &Types::INTEGER
        end

        feed.file :fare_rules do |file|
          file.col :fare_id, required: true
          file.col :route_id
          file.col :origin_id
          file.col :destination_id
          file.col :contains_id
        end

        # Fares v2

        feed.file :timeframes do |file|
          file.col :timeframe_group_id, required: true
          file.col :start_time, &Types::TIME
          file.col :end_time, &Types::TIME
          file.col :service_id, required: true
        end

        feed.file :rider_categories do |file|
          file.col :rider_category_id,        required: true, unique: true
          file.col :rider_category_name,      required: true
          file.col :is_default_fare_category, required: true, &file.output_map({ yes: '1' }, :no)
          file.col :eligibility_url
        end

        feed.file :fare_media do |file|
          file.col :fare_media_id, required: true, unique: true
          file.col :fare_media_name
          file.col :fare_media_type,
                   required: true,
                   &file.output_map(none: '0', paper_ticket: '1', transit_card: '2', cemv: '3', mobile_app: '4')
        end

        feed.file :fare_products do |file|
          file.col :fare_product_id, required: true
          file.col :fare_product_name
          file.col :rider_category_id
          file.col :fare_media_id
          file.col :amount,   required: true, &Types::DECIMAL
          file.col :currency, required: true
        end

        feed.file :fare_leg_rules do |file|
          file.col :leg_group_id
          file.col :network_id
          file.col :from_area_id
          file.col :to_area_id
          file.col :from_timeframe_group_id
          file.col :to_timeframe_group_id
          file.col :fare_product_id, required: true
          file.col :rule_priority, &Types::INTEGER
        end

        feed.file :fare_leg_join_rules do |file|
          file.col :from_network_id, required: true
          file.col :to_network_id,   required: true
          file.col :from_stop_id
          file.col :to_stop_id
        end

        feed.file :fare_transfer_rules do |file|
          file.col :from_leg_group_id
          file.col :to_leg_group_id
          file.col :transfer_count, &Types::INTEGER
          file.col :duration_limit, &Types::INTEGER
          file.col :duration_limit_type,
                   &file.output_map(
                     departure_to_arrival: '0',
                     departure_to_departure: '1',
                     arrival_to_departure: '2',
                     arrival_to_arrival: '3'
                   )
          file.col :fare_transfer_type,
                   required: true,
                   &file.output_map(
                     from_leg_plus_transfer: '0',
                     from_leg_plus_transfer_plus_to_leg: '1',
                     transfer_only: '2'
                   )
          file.col :fare_product_id
        end

        feed.file :areas do |file|
          file.col :area_id, required: true, unique: true
          file.col :area_name
        end

        feed.file :stop_areas do |file|
          file.col :area_id, required: true
          file.col :stop_id, required: true
        end

        feed.file :networks do |file|
          file.col :network_id, required: true, unique: true
          file.col :network_name
        end

        feed.file :route_networks do |file|
          file.col :network_id, required: true
          file.col :route_id,   required: true, unique: true
        end

        # Shapes, frequencies, transfers, and stations

        feed.file :shapes do |file|
          file.col :shape_id,          required: true
          file.col :shape_pt_lat,      required: true, &Types::FLOAT
          file.col :shape_pt_lon,      required: true, &Types::FLOAT
          file.col :shape_pt_sequence, required: true, &Types::INTEGER
          file.col :shape_dist_traveled, &Types::FLOAT
        end

        feed.file :frequencies do |file|
          file.col :trip_id,      required: true
          file.col :start_time,   required: true, &Types::TIME
          file.col :end_time,     required: true, &Types::TIME
          file.col :headway_secs, required: true, &Types::INTEGER
          file.col :exact_times, &file.output_map({ exact: '1' }, :inexact)
        end

        feed.file :transfers do |file|
          file.col :from_stop_id
          file.col :to_stop_id
          file.col :from_route_id
          file.col :to_route_id
          file.col :from_trip_id
          file.col :to_trip_id
          file.col :transfer_type,
                   required: true,
                   &file.output_map({
                                      timed_transfer: '1',
                                      minimum_time_required: '2',
                                      impossible: '3',
                                      in_seat: '4',
                                      in_seat_not_allowed: '5'
                                    }, :recommended)
          file.col :min_transfer_time, &Types::INTEGER
        end

        feed.file :pathways do |file|
          file.col :pathway_id,   required: true, unique: true
          file.col :from_stop_id, required: true
          file.col :to_stop_id,   required: true
          file.col :pathway_mode,
                   required: true,
                   &file.output_map(
                     walkway: '1',
                     stairs: '2',
                     moving_sidewalk: '3',
                     escalator: '4',
                     elevator: '5',
                     fare_gate: '6',
                     exit_gate: '7'
                   )
          file.col :is_bidirectional, required: true, &file.output_map(unidirectional: '0', bidirectional: '1')
          file.col :length, &Types::FLOAT
          file.col :traversal_time, &Types::INTEGER
          file.col :stair_count, &Types::INTEGER
          file.col :max_slope, &Types::FLOAT
          file.col :min_width, &Types::FLOAT
          file.col :signposted_as
          file.col :reversed_signposted_as
        end

        feed.file :levels do |file|
          file.col :level_id,    required: true, unique: true
          file.col :level_index, required: true, &Types::FLOAT
          file.col :level_name
        end

        # Flexible services (GTFS-Flex)

        feed.file :location_groups do |file|
          file.col :location_group_id, required: true, unique: true
          file.col :location_group_name
        end

        feed.file :location_group_stops do |file|
          file.col :location_group_id, required: true
          file.col :stop_id,           required: true
        end

        feed.file :booking_rules do |file|
          file.col :booking_rule_id, required: true, unique: true
          file.col :booking_type,    required: true, &file.output_map(real_time: '0', same_day: '1', prior_days: '2')
          file.col :prior_notice_duration_min, &Types::INTEGER
          file.col :prior_notice_duration_max, &Types::INTEGER
          file.col :prior_notice_last_day, &Types::INTEGER
          file.col :prior_notice_last_time, &Types::TIME
          file.col :prior_notice_start_day, &Types::INTEGER
          file.col :prior_notice_start_time, &Types::TIME
          file.col :prior_notice_service_id
          file.col :message
          file.col :pickup_message
          file.col :drop_off_message
          file.col :phone_number
          file.col :info_url
          file.col :booking_url
        end

        # Notices

        feed.file :notices do |file|
          file.col :notice_id,    required: true, unique: true
          file.col :display_text, required: true
        end

        feed.file :notice_assignments do |file|
          file.col :notice_id,  required: true
          file.col :table_name, required: true
          file.col :record_id,  required: true
        end

        feed.file :trip_segments do |file|
          file.col :trip_segment_id,    required: true, unique: true
          file.col :trip_id,            required: true
          file.col :from_stop_sequence, required: true, &Types::INTEGER
          file.col :to_stop_sequence,   required: true, &Types::INTEGER
        end

        # Dataset information

        feed.file :translations do |file|
          file.col :table_name,  required: true
          file.col :field_name,  required: true
          file.col :language,    required: true
          file.col :translation, required: true
          file.col :record_id
          file.col :record_sub_id
          file.col :field_value
        end

        feed.file :feed_info do |file|
          file.col :feed_publisher_name, required: true
          file.col :feed_publisher_url,  required: true
          file.col :feed_lang,           required: true
          file.col :default_lang
          file.col :feed_start_date, &Types::DATE
          file.col :feed_end_date, &Types::DATE
          file.col :feed_version
          file.col :feed_contact_email
          file.col :feed_contact_url
        end

        feed.file :attributions do |file|
          file.col :attribution_id, unique: true
          file.col :agency_id
          file.col :route_id
          file.col :trip_id
          file.col :organization_name, required: true
          file.col :is_producer,  &file.output_map({ yes: '1' }, :no)
          file.col :is_operator,  &file.output_map({ yes: '1' }, :no)
          file.col :is_authority, &file.output_map({ yes: '1' }, :no)
          file.col :attribution_url
          file.col :attribution_email
          file.col :attribution_phone
        end

        feed.file :licenses do |file|
          file.col :licensed_table_name, unique: true
          file.col :license_spdx_id
          file.col :custom_license_url
        end
      end.freeze
    end
  end
end
