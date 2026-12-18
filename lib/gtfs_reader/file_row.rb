# frozen_string_literal: true

module GtfsReader
  # A single row read from a file in a feed.
  class FileRow
    # @return [Integer] the zero-based index of this row among the file's data
    #   rows (excluding the header row)
    attr_reader :line_number

    # @return [Array<Symbol>] the names of the columns in this row
    attr_reader :headers

    # @param line_number [Integer] the zero-based index of this row among the
    #   file's data rows
    # @param headers [Array<Symbol>] the names of the columns in this row
    # @param data [CSV::Row, Hash{Symbol => String}] the raw data for this row
    # @param definition [Config::FileDefinition] the definition of the file's
    #   columns
    # @param do_parse [Boolean] if values should be parsed by their column's
    #   parser. Otherwise, the raw values are returned.
    def initialize(line_number, headers, data, definition, do_parse)
      @line_number = line_number
      @headers = headers
      @data = data
      @definition = definition
      @do_parse = do_parse
      @parsed = {}
      @parsing = []
    end

    # @param column [Symbol] the name of the column to fetch
    # @return [Object] the value of the column in this row, parsed by the
    #   column's parser unless parsing is disabled
    # @raise [ParserRecursionError] if the column's parser refers back to the
    #   column itself, directly or through other columns' parsers
    # @see #raw
    def [](column)
      return raw(column) unless @do_parse
      return @parsed[column] if @parsed.key?(column)

      @parsed[column] = parse(column)
    end

    # @param column [Symbol] the name of a column
    # @return [Boolean] if this row has the given column
    def col?(column)
      @headers.include?(column)
    end

    # @param column [Symbol] the name of a column
    # @return [Boolean] if the file's definition includes the given column,
    #   whether or not it appears in this row
    def defined_col?(column)
      !@definition[column].nil?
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
      definition = @definition[column]
      return raw(column) unless definition

      if @parsing.include?(column)
        cycle = [*@parsing.drop_while { |c| c != column }, column].join(' -> ')
        raise ParserRecursionError, "Parser for '#{column}' refers to itself: #{cycle}"
      end

      begin
        @parsing.push(column)
        ParserContext.new(self).instance_exec(raw(column), &definition.parser)
      ensure
        @parsing.pop
      end
    end

    # The context in which a column's parser is evaluated. Any method call
    # returns the value of the column with that name in the current row.
    #
    # Columns which are defined in the file's definition but missing from the
    # file have a value of +nil+.
    class ParserContext
      # @param file_row [FileRow] the row being parsed
      def initialize(file_row)
        @file_row = file_row
      end

      # @return [Object] the value of the column named after the called method
      # @raise [NoMethodError] if no such column exists
      def method_missing(column, *args)
        return super unless args.empty? && column?(column)

        @file_row.col?(column) ? @file_row[column] : nil
      end

      # @return [Boolean] if a column named +name+ exists
      def respond_to_missing?(name, include_private = false)
        column?(name) || super
      end

      private

      def column?(name)
        @file_row.col?(name) || @file_row.defined_col?(name)
      end
    end
  end
end
