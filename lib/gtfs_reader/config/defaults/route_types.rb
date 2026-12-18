# frozen_string_literal: true

module GtfsReader
  module Config
    module Defaults
      # Parses the +route_type+ column of +routes.txt+.
      #
      # Besides the basic route types in the GTFS reference, many feeds
      # (particularly European ones) use the "extended" route types, based on
      # the Hierarchical Vehicle Type (HVT) codes. These are mapped to the
      # equivalent basic type, so that, for example, both +3+ (bus) and +702+
      # (express bus) are parsed as +:bus+.
      #
      # A few extended categories have no basic equivalent: these are parsed as
      # +:air+, +:taxi+, or +:miscellaneous+.
      #
      # @see https://developers.google.com/transit/gtfs/reference/extended-route-types
      module RouteTypes
        # The basic route types, from the GTFS reference.
        BASIC = {
          0 => :tram,
          1 => :subway,
          2 => :rail,
          3 => :bus,
          4 => :ferry,
          5 => :cable_car, # A cable tram, like San Francisco's
          6 => :gondola,   # An aerial lift
          7 => :funicular,
          11 => :trolleybus,
          12 => :monorail
        }.freeze

        # Extended route types, by range, and the basic type each maps to.
        # Checked in order, so specific codes come before their ranges.
        EXTENDED = [
          [100..199, :rail],         # Railway service
          [200..299, :bus],          # Coach service
          [300..399, :rail],         # Suburban railway
          [405..405, :monorail],     # Urban railway: monorail
          [400..499, :subway],       # Urban railway
          [500..699, :subway],       # Metro and underground services
          [700..799, :bus],          # Bus service
          [800..899, :trolleybus],   # Trolleybus service
          [900..999, :tram],         # Tram service
          [1000..1099, :ferry],      # Water transport service
          [1100..1199, :air],        # Air service: no basic equivalent
          [1200..1299, :ferry],      # Ferry service
          [1300..1399, :gondola],    # Aerial lift service
          [1400..1499, :funicular],  # Funicular service
          [1500..1599, :taxi],       # Taxi service: no basic equivalent
          [1600..1799, :miscellaneous] # Self drive and miscellaneous services
        ].freeze

        module_function

        # @param value [String, nil] a raw +route_type+ value
        # @return [Symbol] the basic route type, or +:unknown+ if the value
        #   isn't a recognized route type
        def parse(value)
          code = Integer(value.to_s.strip, 10, exception: false) or return :unknown

          BASIC.fetch(code) do
            EXTENDED.find { |range, _| range.cover?(code) }&.last || :unknown
          end
        end
      end
    end
  end
end
