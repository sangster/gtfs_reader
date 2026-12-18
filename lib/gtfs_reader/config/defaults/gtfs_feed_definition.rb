# frozen_string_literal: true

require_relative '../feed_definition'
require_relative 'route_types'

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
      # Enumerated values are parsed to symbols. Values the reference doesn't
      # define become +nil+, unless the reference gives an empty value a
      # meaning, in which case they share that meaning.
      #
      # This definition is shared by every {Source} that doesn't define its own,
      # so don't modify it; use {Source#feed_definition} instead.
      #
      # You can use this definition in most cases. A custom definition is only
      # needed to read a feed that differs from the reference in some critical
      # way (remember that these feeds are not always created by
      # technically-proficient people).
      #
      # @see https://gtfs.org/documentation/schedule/reference/
      FEED_DEFINITION = FeedDefinition.new.tap do |feed|
        feed.instance_exec do
          file :agency, required: true do
            col :agency_id, unique: true
            col :agency_name,     required: true
            col :agency_url,      required: true
            col :agency_timezone, required: true
            col :agency_lang
            col :agency_phone
            col :agency_fare_url
            col :agency_email
            col :cemv_support, &output_map({ supported: '1', not_supported: '2' }, :unknown)
          end

          file :stops do
            col :stop_id, required: true, unique: true
            col :stop_code
            col :stop_name
            col :tts_stop_name
            col :stop_desc
            col :stop_lat
            col :stop_lon
            col :zone_id
            col :stop_url
            col :location_type,
                &output_map({
                              station: '1',
                              entrance: '2',
                              generic_node: '3',
                              boarding_area: '4'
                            }, :stop)
            col :parent_station
            col :stop_timezone

            # The meaning depends on whether this is a parentless stop, or a
            # child stop or station entrance.
            col :wheelchair_boarding do |val|
              if parent_station.to_s.empty?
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

            col :level_id
            col :platform_code
            col :stop_access, &output_map(via_station: '0', from_street: '1')
          end

          file :routes, required: true do
            col :route_id, required: true, unique: true
            col :agency_id
            col :route_short_name
            col :route_long_name
            col :route_desc
            col(:route_type, required: true) { |value| RouteTypes.parse(value) }
            col :route_url
            col :route_color
            col :route_text_color
            col :route_sort_order
            col :continuous_pickup,
                &output_map({
                              continuous: '0',
                              none: '1',
                              phone_agency: '2',
                              coordinate_with_driver: '3'
                            }, :none)
            col :continuous_drop_off,
                &output_map({
                              continuous: '0',
                              none: '1',
                              phone_agency: '2',
                              coordinate_with_driver: '3'
                            }, :none)
            col :network_id
            col :cemv_support, &output_map({ supported: '1', not_supported: '2' }, :unknown)
          end

          file :trips, required: true do
            col :route_id,   required: true
            col :service_id, required: true
            col :trip_id,    required: true, unique: true
            col :trip_headsign
            col :trip_short_name
            col :direction_id, &output_map(primary: '0', opposite: '1')
            col :block_id
            col :shape_id
            col :wheelchair_accessible, &output_map({ yes: '1', no: '2' }, :unknown)
            col :bikes_allowed,         &output_map({ yes: '1', no: '2' }, :unknown)
            col :cars_allowed,          &output_map({ yes: '1', no: '2' }, :unknown)
            col :safe_duration_factor
            col :safe_duration_offset
          end

          file :stop_times, required: true do
            col :trip_id, required: true
            col :arrival_time
            col :departure_time
            col :stop_id
            col :location_group_id
            col :location_id
            col :stop_sequence, required: true
            col :stop_headsign
            col :start_pickup_drop_off_window
            col :end_pickup_drop_off_window
            col :pickup_type,
                &output_map({
                              none: '1',
                              phone_agency: '2',
                              coordinate_with_driver: '3'
                            }, :regular)
            col :drop_off_type,
                &output_map({
                              none: '1',
                              phone_agency: '2',
                              coordinate_with_driver: '3'
                            }, :regular)
            col :continuous_pickup,
                &output_map({
                              continuous: '0',
                              none: '1',
                              phone_agency: '2',
                              coordinate_with_driver: '3'
                            }, :none)
            col :continuous_drop_off,
                &output_map({
                              continuous: '0',
                              none: '1',
                              phone_agency: '2',
                              coordinate_with_driver: '3'
                            }, :none)
            col :shape_dist_traveled
            col :timepoint, &output_map({ approximate: '0', exact: '1' }, :exact)
            col :pickup_booking_rule_id
            col :drop_off_booking_rule_id
          end

          file :calendar do
            col :service_id, required: true, unique: true
            col :monday,     required: true, &output_map(yes: '1', no: '0')
            col :tuesday,    required: true, &output_map(yes: '1', no: '0')
            col :wednesday,  required: true, &output_map(yes: '1', no: '0')
            col :thursday,   required: true, &output_map(yes: '1', no: '0')
            col :friday,     required: true, &output_map(yes: '1', no: '0')
            col :saturday,   required: true, &output_map(yes: '1', no: '0')
            col :sunday,     required: true, &output_map(yes: '1', no: '0')
            col :start_date, required: true
            col :end_date,   required: true
          end

          file :calendar_dates do
            col :service_id,     required: true
            col :date,           required: true
            col :exception_type, required: true, &output_map(added: '1', removed: '2')
          end

          # Fares v1

          file :fare_attributes do
            col :fare_id,        required: true, unique: true
            col :price,          required: true
            col :currency_type,  required: true
            col :payment_method, required: true, &output_map(on_board: '0', before: '1')
            col :transfers,      required: true, &output_map({ none: '0', once: '1', twice: '2' }, :unlimited)
            col :agency_id
            col :transfer_duration
          end

          file :fare_rules do
            col :fare_id, required: true
            col :route_id
            col :origin_id
            col :destination_id
            col :contains_id
          end

          # Fares v2

          file :timeframes do
            col :timeframe_group_id, required: true
            col :start_time
            col :end_time
            col :service_id, required: true
          end

          file :rider_categories do
            col :rider_category_id,        required: true, unique: true
            col :rider_category_name,      required: true
            col :is_default_fare_category, required: true, &output_map({ yes: '1' }, :no)
            col :eligibility_url
          end

          file :fare_media do
            col :fare_media_id, required: true, unique: true
            col :fare_media_name
            col :fare_media_type,
                required: true,
                &output_map(none: '0', paper_ticket: '1', transit_card: '2', cemv: '3', mobile_app: '4')
          end

          file :fare_products do
            col :fare_product_id, required: true
            col :fare_product_name
            col :rider_category_id
            col :fare_media_id
            col :amount,   required: true
            col :currency, required: true
          end

          file :fare_leg_rules do
            col :leg_group_id
            col :network_id
            col :from_area_id
            col :to_area_id
            col :from_timeframe_group_id
            col :to_timeframe_group_id
            col :fare_product_id, required: true
            col :rule_priority
          end

          file :fare_leg_join_rules do
            col :from_network_id, required: true
            col :to_network_id,   required: true
            col :from_stop_id
            col :to_stop_id
          end

          file :fare_transfer_rules do
            col :from_leg_group_id
            col :to_leg_group_id
            col :transfer_count
            col :duration_limit
            col :duration_limit_type,
                &output_map(
                  departure_to_arrival: '0',
                  departure_to_departure: '1',
                  arrival_to_departure: '2',
                  arrival_to_arrival: '3'
                )
            col :fare_transfer_type,
                required: true,
                &output_map(
                  from_leg_plus_transfer: '0',
                  from_leg_plus_transfer_plus_to_leg: '1',
                  transfer_only: '2'
                )
            col :fare_product_id
          end

          file :areas do
            col :area_id, required: true, unique: true
            col :area_name
          end

          file :stop_areas do
            col :area_id, required: true
            col :stop_id, required: true
          end

          file :networks do
            col :network_id, required: true, unique: true
            col :network_name
          end

          file :route_networks do
            col :network_id, required: true
            col :route_id,   required: true, unique: true
          end

          # Shapes, frequencies, transfers, and stations

          file :shapes do
            col :shape_id,          required: true
            col :shape_pt_lat,      required: true
            col :shape_pt_lon,      required: true
            col :shape_pt_sequence, required: true
            col :shape_dist_traveled
          end

          file :frequencies do
            col :trip_id,      required: true
            col :start_time,   required: true
            col :end_time,     required: true
            col :headway_secs, required: true
            col :exact_times, &output_map({ exact: '1' }, :inexact)
          end

          file :transfers do
            col :from_stop_id
            col :to_stop_id
            col :from_route_id
            col :to_route_id
            col :from_trip_id
            col :to_trip_id
            col :transfer_type,
                required: true,
                &output_map({
                              timed_transfer: '1',
                              minimum_time_required: '2',
                              impossible: '3',
                              in_seat: '4',
                              in_seat_not_allowed: '5'
                            }, :recommended)
            col :min_transfer_time
          end

          file :pathways do
            col :pathway_id,   required: true, unique: true
            col :from_stop_id, required: true
            col :to_stop_id,   required: true
            col :pathway_mode,
                required: true,
                &output_map(
                  walkway: '1',
                  stairs: '2',
                  moving_sidewalk: '3',
                  escalator: '4',
                  elevator: '5',
                  fare_gate: '6',
                  exit_gate: '7'
                )
            col :is_bidirectional, required: true, &output_map(unidirectional: '0', bidirectional: '1')
            col :length
            col :traversal_time
            col :stair_count
            col :max_slope
            col :min_width
            col :signposted_as
            col :reversed_signposted_as
          end

          file :levels do
            col :level_id,    required: true, unique: true
            col :level_index, required: true
            col :level_name
          end

          # Flexible services (GTFS-Flex)

          file :location_groups do
            col :location_group_id, required: true, unique: true
            col :location_group_name
          end

          file :location_group_stops do
            col :location_group_id, required: true
            col :stop_id,           required: true
          end

          file :booking_rules do
            col :booking_rule_id, required: true, unique: true
            col :booking_type,    required: true, &output_map(real_time: '0', same_day: '1', prior_days: '2')
            col :prior_notice_duration_min
            col :prior_notice_duration_max
            col :prior_notice_last_day
            col :prior_notice_last_time
            col :prior_notice_start_day
            col :prior_notice_start_time
            col :prior_notice_service_id
            col :message
            col :pickup_message
            col :drop_off_message
            col :phone_number
            col :info_url
            col :booking_url
          end

          # Notices

          file :notices do
            col :notice_id,    required: true, unique: true
            col :display_text, required: true
          end

          file :notice_assignments do
            col :notice_id,  required: true
            col :table_name, required: true
            col :record_id,  required: true
          end

          file :trip_segments do
            col :trip_segment_id,    required: true, unique: true
            col :trip_id,            required: true
            col :from_stop_sequence, required: true
            col :to_stop_sequence,   required: true
          end

          # Dataset information

          file :translations do
            col :table_name,  required: true
            col :field_name,  required: true
            col :language,    required: true
            col :translation, required: true
            col :record_id
            col :record_sub_id
            col :field_value
          end

          file :feed_info do
            col :feed_publisher_name, required: true
            col :feed_publisher_url,  required: true
            col :feed_lang,           required: true
            col :default_lang
            col :feed_start_date
            col :feed_end_date
            col :feed_version
            col :feed_contact_email
            col :feed_contact_url
          end

          file :attributions do
            col :attribution_id, unique: true
            col :agency_id
            col :route_id
            col :trip_id
            col :organization_name, required: true
            col :is_producer,  &output_map({ yes: '1' }, :no)
            col :is_operator,  &output_map({ yes: '1' }, :no)
            col :is_authority, &output_map({ yes: '1' }, :no)
            col :attribution_url
            col :attribution_email
            col :attribution_phone
          end

          file :licenses do
            col :licensed_table_name, unique: true
            col :license_spdx_id
            col :custom_license_url
          end
        end
      end
    end
  end
end
