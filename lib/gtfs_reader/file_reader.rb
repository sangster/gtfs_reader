# frozen_string_literal: true

require 'csv'
require_relative 'file_row'
require_relative 'unique_value_check'

module GtfsReader
  # Options for parsing the CSV files in a feed.
  CSV_OPTIONS = {
    headers: :first_row,
    return_headers: true,
    header_converters: :symbol
  }.freeze

  # Iterates over the rows in a single CSV file, using a
  # {Config::FileDefinition} to choose and parse its columns.
  #
  # Only the columns in both the file and its definition are read. Other columns
  # are ignored.
  #
  # Most users won't use this class directly; see {Feed#each}.
  #
  # @example
  #   File.open('stops.txt', 'r:bom|utf-8') do |io|
  #     reader = GtfsReader::FileReader.new(io, GtfsReader.default_feed_definition[:stops])
  #     reader.each { |row| puts row[:stop_name] }
  #   end
  class FileReader
    include Enumerable

    # @return [Config::FileDefinition] the definition of the file
    attr_reader :definition

    # @return [Hash{Symbol => Config::Column}] the defined columns found in the
    #   file, in the order they appear in the file
    attr_reader :columns

    # @return [Array<Symbol>] the names of the defined columns found in the
    #   file, in the order they appear in the file. This is the order of the
    #   values in each row, when rows are returned as arrays.
    attr_reader :col_names

    # @param data [IO, String] the file's CSV data, including its header row
    # @param definition [Config::FileDefinition] describes the expected columns
    #   in this file
    # @param parse [Boolean] if each value should be parsed by its column's
    #   {Config::Column#parser parser}
    # @param validate [Boolean] if the file's headers should be checked
    #   against the definition, logging the result at +DEBUG+ level
    # @param hash [Boolean] if rows should be returned as a +Hash+, rather
    #   than an +Array+
    # @param check_unique [false, :warn, :raise] whether to check, as rows
    #   are read, that the values of the definition's
    #   {Config::Column#unique? unique} columns are not repeated. See
    #   {UniqueValueCheck}.
    # @raise [RequiredColumnsMissing] if +validate+ is set and the file lacks
    #   columns marked as required in the definition
    # @raise [ArgumentError] if +check_unique+ is invalid
    def initialize(data, definition, parse: true, validate: false, hash: true, check_unique: false) # rubocop:disable Metrics/ParameterLists
      @csv = CSV.new(data, **CSV_OPTIONS)
      @definition = definition
      @parse = parse
      @return_hash = hash

      @csv_headers = @csv.shift&.headers || []
      @col_names = @csv_headers.select { |h| definition[h] }.uniq
      @columns = @col_names.to_h { |name| [name, definition[name]] }

      validate_columns if validate
      @unique_check = unique_check(check_unique)
    end

    # @return [String] the name of the file, from its definition
    def filename
      @definition.filename
    end

    # @overload each(&block)
    #   @yieldparam row [Hash, Array] the next row of the file, as a +Hash+ or
    #     +Array+, depending on the +hash+ option
    #   @return [void]
    #   @raise [InvalidValueError] if a value can't be parsed
    # @overload each
    #   @return [Enumerator] an enumerator over the remaining rows
    # @see FileRow#to_hash
    # @see FileRow#to_a
    def each
      return to_enum(:each) unless block_given?

      while (row = shift)
        yield(@return_hash ? row.to_hash : row.to_a)
      end
    end

    # @return [FileRow, nil] the next row from the file, or +nil+ at the end of
    #   the file
    # @raise [DuplicateValueError] if +check_unique+ is +:raise+ and the row
    #   repeats a unique value
    def shift
      row = @csv.shift or return

      @unique_check&.check(row, @csv.lineno)
      FileRow.new(@csv.lineno, @col_names, row, @definition, parse: @parse)
    end

    private

    def unique_check(mode)
      return unless UniqueValueCheck.enabled?(mode)

      columns = @definition.unique_columns.map(&:name) & @col_names
      UniqueValueCheck.new(filename, columns, mode) unless columns.empty?
    end

    def validate_columns
      prefix = "#{Log.color(filename, :yellow)}:"

      missing = log_columns(prefix, 'required columns', :magenta, @definition.required_columns, :green, :red)
      log_columns(prefix, 'optional columns', :cyan, @definition.optional_columns, :cyan, :light_yellow)

      raise RequiredColumnsMissing, missing unless missing.empty?
    end

    # Log which of the expected columns were found in the file.
    # @return [Array<Symbol>] the names of the expected columns which are
    #   missing from the file
    def log_columns(prefix, title, title_color, expected, found_color, missing_color) # rubocop:disable Metrics/ParameterLists
      return [] if expected.empty?

      Log.debug { "#{prefix} #{Log.color(title, title_color)}" }
      expected.map(&:name).reject do |name|
        found = @csv_headers.include?(name)
        Log.debug do
          mark = found ? Log.color('✔', found_color) : Log.color('✘', missing_color)
          "#{prefix} #{name.to_s.rjust(column_width)} [#{mark}]"
        end
        found
      end
    end

    def column_width
      @column_width ||= @definition.column_names.map { |n| n.to_s.length }.max
    end
  end
end
