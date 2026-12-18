# frozen_string_literal: true

module GtfsReader
  # A single row read from a file in a feed.
  #
  # Values are parsed by their column's parser when first read, and cached.
  class FileRow
    # @return [Integer] the line of this row in the file, counting the header
    #   row as line 1. Each row counts as one line, even if a quoted value
    #   in it contains line breaks.
    attr_reader :line_number

    # @return [Array<Symbol>] the names of the columns in this row
    attr_reader :headers

    # @param line_number [Integer] the line of this row in the file, counting
    #   the header row as line 1
    # @param headers [Array<Symbol>] the names of the columns in this row
    # @param data [CSV::Row, Hash{Symbol => String}] the raw data for this row
    # @param definition [Config::FileDefinition] the definition of the file's
    #   columns
    # @param parse [Boolean] if values should be parsed by their column's
    #   parser. Otherwise, the raw values are returned.
    def initialize(line_number, headers, data, definition, parse: true)
      @line_number = line_number
      @headers = headers
      @data = data
      @definition = definition
      @parse = parse
      @parsed = {}
      @parsing = []
    end

    # Fetch a column's value. Parsers may use this to refer to other columns
    # in the same row.
    #
    # A column which is defined, but missing from the file, has a value of
    # +nil+, or whatever its parser makes of +nil+.
    #
    # @param column [Symbol] the name of the column to fetch
    # @return [Object] the value of the column in this row, parsed by the
    #   column's parser unless parsing is disabled
    # @raise [ParserRecursionError] if the column's parser refers back to the
    #   column itself, directly or through other columns' parsers
    # @raise [InvalidValueError] if the column's parser can't parse the value
    # @see #raw
    def [](column)
      return raw(column) unless @parse
      return @parsed[column] if @parsed.key?(column)

      @parsed[column] = parse(column)
    end

    # @param column [Symbol] the name of a column
    # @return [Boolean] if this row has the given column
    def col?(column)
      @headers.include?(column)
    end

    # @param column [Symbol] the name of the column to fetch
    # @return [String, nil] the unparsed value of the column in this row
    def raw(column)
      @data[column]
    end

    # @return [Hash{Symbol => Object}] this row, mapping each column's name to
    #   its value
    def to_hash
      headers.to_h { |h| [h, self[h]] }
    end
    alias to_h to_hash

    # @return [Array] this row's values, in the order of {#headers}
    def to_a
      headers.map { |h| self[h] }
    end

    private

    def parse(column)
      definition = @definition[column] or return raw(column)
      check_recursion(column)

      begin
        @parsing.push(column)
        definition.parse(raw(column), self)
      rescue InvalidValueError => e
        raise if e.located?

        raise e.locate(filename: @definition.filename, column:, line: line_number)
      ensure
        @parsing.pop
      end
    end

    def check_recursion(column)
      return unless @parsing.include?(column)

      cycle = [*@parsing.drop_while { |c| c != column }, column].join(' -> ')
      raise ParserRecursionError, "Parser for '#{column}' refers to itself: #{cycle}"
    end
  end
end
