# frozen_string_literal: true

require 'bigdecimal'
require 'date'
require_relative '../service_time'

module GtfsReader
  module Config
    # Parsers for the GTFS field types, for use as {Column} parsers.
    #
    # Each converts a raw value to a Ruby object, and returns +nil+ for an
    # empty value. An invalid value raises {InvalidValueError}, which
    # {FileRow} completes with the file, column, and line it came from.
    #
    # @example In a custom feed definition
    #   feed.file(:drivers) do |file|
    #     file.col :hired_on, &GtfsReader::Config::Types::DATE
    #     file.col :shift_start, &GtfsReader::Config::Types::TIME
    #   end
    module Types
      # Parses an +Integer+, like +stop_sequence+.
      INTEGER = lambda do |value|
        Types.convert(value, 'an integer') { |v| Integer(v, 10) }
      end

      # Parses a +Float+, like +stop_lat+ or +shape_dist_traveled+.
      FLOAT = lambda do |value|
        Types.convert(value, 'a number') { |v| Float(v) }
      end

      # Parses a +BigDecimal+, for currency amounts like +price+, which
      # +Float+ can't represent exactly.
      DECIMAL = lambda do |value|
        Types.convert(value, 'a number') { |v| BigDecimal(v) }
      end

      # Parses a +Date+, in the GTFS format +YYYYMMDD+, like +start_date+.
      DATE = lambda do |value|
        Types.convert(value, 'a YYYYMMDD date') do |v|
          raise ArgumentError unless v.match?(/\A\d{8}\z/)

          Date.strptime(v, '%Y%m%d')
        end
      end

      # Parses a {ServiceTime}, like +arrival_time+.
      TIME = lambda do |value|
        Types.convert(value, 'an H:MM:SS time') { |v| ServiceTime.parse(v) }
      end

      # Convert a raw value, returning +nil+ if it is empty.
      #
      # @param value [String, nil] the raw value
      # @param description [String] what the value should be, for the error
      #   message, like +"an integer"+
      # @yieldparam value [String] the value, stripped of whitespace
      # @yieldreturn [Object] the converted value
      # @return [Object, nil] the converted value
      # @raise [InvalidValueError] if the block raises +ArgumentError+
      def self.convert(value, description)
        stripped = value.to_s.strip
        return nil if stripped.empty?

        yield stripped
      rescue ArgumentError, TypeError
        raise InvalidValueError, "#{value.inspect} is not #{description}"
      end
    end
  end
end
