# frozen_string_literal: true

require 'csv'
require_relative 'file_row'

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
  # @example
  #   File.open('stops.txt') do |io|
  #     reader = FileReader.new(io, GtfsReader::Config::Defaults::FEED_DEFINITION.file(:stops))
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
    # @param validate [Boolean] if the file's headers should be checked, and
    #   logged, against the definition
    # @param hash [Boolean] if rows should be returned as a +Hash+, rather
    #   than an +Array+
    # @raise [RequiredColumnsMissing] if +validate+ is set and the file lacks
    #   columns marked as required in the definition
    def initialize(data, definition, parse: true, validate: false, hash: true)
      @csv = CSV.new(data, **CSV_OPTIONS)
      @definition = definition
      @do_parse = parse
      @return_hash = hash
      @index = 0

      @csv_headers = @csv.shift&.headers || []
      @col_names = @csv_headers.select { |h| definition[h] }.uniq
      @columns = @col_names.to_h { |name| [name, definition[name]] }

      validate_columns if validate
    end

    # @return [String] the name of the file, from its definition
    def filename
      @definition.filename
    end

    # @overload each(&block)
    #   @yieldparam row [Hash, Array] the next row of the file, as a +Hash+ or
    #     +Array+, depending on the +hash+ option
    #   @return [void]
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
    def shift
      row = @csv.shift or return

      FileRow.new(@index, @col_names, row, @definition, @do_parse).tap { @index += 1 }
    end

    private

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

      Log.info { "#{prefix} #{Log.color(title, title_color)}" }
      expected.map(&:name).reject do |name|
        found = @csv_headers.include?(name)
        Log.info do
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
