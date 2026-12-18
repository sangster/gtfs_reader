# frozen_string_literal: true

module GtfsReader
  ServiceTime = Data.define(:seconds) # The class body follows, so its constants are scoped to it.

  # A time of day in a GTFS feed, like +arrival_time+ in +stop_times.txt+.
  #
  # GTFS times are measured from "noon minus 12 hours" on the service day, and
  # may exceed +24:00:00+ for trips which run past midnight: a trip leaving at
  # 1:30am the next morning, on the same service day, departs at +25:30:00+.
  # So they can't be represented by +Time+, and are kept as a number of
  # seconds instead.
  #
  # @example
  #   time = GtfsReader::ServiceTime.parse('25:30:00')
  #   time.seconds # => 91800
  #   time.hours   # => 25
  #   time.to_s    # => "25:30:00"
  #   time > GtfsReader::ServiceTime.parse('8:00:00') # => true
  class ServiceTime
    include Comparable

    # The format of GTFS times: +H:MM:SS+ or +HH:MM:SS+.
    PATTERN = /\A(\d+):([0-5]\d):([0-5]\d)\z/

    # @param value [String] a GTFS time, like +"8:05:00"+ or +"25:30:00"+
    # @return [ServiceTime]
    # @raise [ArgumentError] if +value+ is not a GTFS time
    def self.parse(value)
      match = PATTERN.match(value.to_s.strip) or raise ArgumentError, "not a GTFS time: #{value.inspect}"

      hours, minutes, seconds = match.captures.map { |part| Integer(part, 10) }
      new(seconds: (hours * 3600) + (minutes * 60) + seconds)
    end

    # @return [Integer] the whole hours past the start of the service day
    def hours
      seconds / 3600
    end

    # @return [Integer] the minutes past the hour
    def minutes
      (seconds % 3600) / 60
    end

    # @return [Integer] the minutes and seconds past the hour, in seconds
    def seconds_past_minute
      seconds % 60
    end

    # @param other [ServiceTime]
    # @return [Integer, nil]
    def <=>(other)
      seconds <=> other.seconds if other.is_a?(ServiceTime)
    end

    # @return [String] this time as +HH:MM:SS+
    def to_s
      format('%<h>02d:%<m>02d:%<s>02d', h: hours, m: minutes, s: seconds_past_minute)
    end

    # @return [Integer] the number of seconds since the start of the service
    #   day
    def to_i
      seconds
    end

    # @return [String] a description of this time, like
    #   +"#<GtfsReader::ServiceTime 25:30:00>"+
    def inspect
      "#<#{self.class} #{self}>"
    end
  end
end
