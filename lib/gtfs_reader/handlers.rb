# frozen_string_literal: true

module GtfsReader
  Batch = Data.define(:file, :rows, :columns, :total)

  # A batch of rows from a file, given to an {Config::Source#on_batch
  # on_batch} handler.
  #
  # @!attribute [r] file
  #   @return [Symbol] the name of the file, without its extension
  # @!attribute [r] rows
  #   @return [Array<Array>, Array<Hash>] the rows in this batch. Each is an
  #     +Array+ of values in the order of {#columns}, or a +Hash+ of column
  #     names to values, depending on the handler's +as:+ option. They can be
  #     changed, for example to add a value to every row before inserting
  #     them.
  # @!attribute [r] columns
  #   @return [Array<Symbol>] the names of the columns in each row, in order
  # @!attribute [r] total
  #   @return [Integer] the number of rows given to the handler so far,
  #     including this batch
  class Batch
    # @return [Integer] the number of rows in this batch
    def size
      rows.size
    end
  end

  # The handlers which receive the rows of a feed's files. See
  # {Config::Source#on} and {Config::Source#on_batch}.
  module Handlers
    # The formats in which rows can be given to a handler.
    FORMATS = %i[hash array].freeze

    # @param format [Symbol] a row format
    # @return [Symbol] the format
    # @raise [ArgumentError] if +format+ is not one of {FORMATS}
    def self.check_format(format)
      return format if FORMATS.include?(format)

      raise ArgumentError, "as: must be one of #{FORMATS.map(&:inspect).join(', ')}, not #{format.inspect}"
    end

    # Gives each row of a file to its callback.
    #
    # @!attribute [r] callback
    #   @return [Proc] called with each row
    # @!attribute [r] format
    #   @return [Symbol] +:hash+ or +:array+
    # @!attribute [r] parse
    #   @return [Boolean] if values are parsed by their column's parser
    RowHandler = Data.define(:callback, :format, :parse) do
      # @return [Hash] the options for reading the handler's file with
      #   {Feed#open_file}
      def reader_options
        { parse:, hash: format == :hash }
      end

      # @param reader [FileReader] the file to read
      # @return [void]
      def call(reader)
        reader.each(&callback)
      end
    end

    # Gives the rows of a file to its callback, in {Batch batches}.
    #
    # @!attribute [r] callback
    #   @return [Proc] called with each {Batch}
    # @!attribute [r] size
    #   @return [Integer] the most rows in a batch
    # @!attribute [r] format
    #   @return [Symbol] +:hash+ or +:array+
    # @!attribute [r] parse
    #   @return [Boolean] if values are parsed by their column's parser
    BatchHandler = Data.define(:callback, :size, :format, :parse) do
      # @return [Hash] the options for reading the handler's file with
      #   {Feed#open_file}
      def reader_options
        { parse:, hash: format == :hash }
      end

      # @param reader [FileReader] the file to read
      # @return [void]
      def call(reader)
        total = 0
        reader.each_slice(size) do |rows|
          total += rows.size
          callback.call(Batch.new(file: reader.definition.name, rows:, columns: reader.col_names, total:))
        end
      end
    end
  end
end
