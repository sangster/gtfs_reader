# frozen_string_literal: true

module GtfsReader
  # Checks that the values of a file's {Config::Column#unique? unique} columns
  # are not repeated, as the file's rows are read.
  #
  # To do so, it remembers every value it has seen in those columns, so its
  # memory use grows with the size of the file. Empty values are not checked,
  # since some unique columns (like +agency_id+) may be left empty.
  #
  # @see Configuration
  class UniqueValueCheck
    # The modes in which uniqueness can be checked:
    # - +:warn+ logs each duplicate value, at +WARN+ level
    # - +:raise+ raises {DuplicateValueError} at the first duplicate value
    MODES = %i[warn raise].freeze

    # @param mode [false, nil, Symbol] a value of the +check_unique+ setting
    # @return [Boolean] if +mode+ enables checking
    # @raise [ArgumentError] if +mode+ is not +false+, +nil+, or one of {MODES}
    def self.enabled?(mode)
      return false if mode.nil? || mode == false
      return true if MODES.include?(mode)

      raise ArgumentError, "check_unique must be false, :warn, or :raise, not #{mode.inspect}"
    end

    # @return [Symbol] one of {MODES}
    attr_reader :mode

    # @param filename [String] the name of the file being checked
    # @param columns [Array<Symbol>] the names of the columns to check
    # @param mode [Symbol] one of {MODES}
    # @raise [ArgumentError] if +mode+ is not one of {MODES}
    def initialize(filename, columns, mode)
      raise ArgumentError, "mode must be one of #{MODES.inspect}, not #{mode.inspect}" unless MODES.include?(mode)

      @filename = filename
      @mode = mode
      @seen = columns.to_h { |column| [column, {}] }
    end

    # Check a row's values against those already seen.
    #
    # Line numbers count the header row as line 1. They match the file's lines
    # unless a quoted value contains line breaks, since each row is counted
    # as one line.
    #
    # @param row [CSV::Row, Hash{Symbol => String}] the row's raw values
    # @param line [Integer] the row's line number in the file
    # @return [void]
    # @raise [DuplicateValueError] if a value was already seen, in +:raise+
    #   mode
    def check(row, line)
      @seen.each do |column, seen|
        value = row[column]
        next if value.nil? || value.empty?

        first_line = seen[value] or next(seen[value] = line)
        duplicate(column, value, line, first_line)
      end
    end

    private

    def duplicate(column, value, line, first_line)
      error = DuplicateValueError.new(filename: @filename, column:, value:, line:, first_line:)
      raise error if mode == :raise

      Log.warn(error.message)
    end
  end
end
