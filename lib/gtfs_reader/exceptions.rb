# frozen_string_literal: true

module GtfsReader
  # The base class of every error raised by GtfsReader.
  class GtfsError < StandardError; end

  # Raised when a remote feed cannot be downloaded.
  class HttpError < GtfsError; end

  # Raised by {GtfsReader.update} when asked to update a source that has not
  # been configured.
  class UnknownSourceError < GtfsError; end

  # Raise this from a {Config::Source#before} callback (or anywhere else during
  # an update) to skip the source without treating it as a failure. Typically
  # used when the feed's identifier shows it has already been imported.
  class SkipSourceError < GtfsError; end

  # Raised when a bulk handler is defined for a file without a +bulk+ block.
  class HandlerMissingError < GtfsError; end

  # Raised when a column parser refers, directly or indirectly, to its own
  # column.
  class ParserRecursionError < GtfsError; end

  # The base class of errors raised while reading the contents of a feed.
  class FileReaderError < GtfsError; end

  # Raised when a file in a feed is missing columns that its
  # {Config::FileDefinition} marks as required.
  class RequiredColumnsMissing < FileReaderError
    # @return [Array<Symbol>] the names of the missing columns
    attr_reader :columns

    # @param columns [Array<Symbol>] the names of the missing columns
    def initialize(columns)
      @columns = columns
      super("Required columns missing: #{columns.join(', ')}")
    end
  end

  # Raised when a feed is missing files that its {Config::FeedDefinition} marks
  # as required.
  class RequiredFilenamesMissing < FileReaderError
    # @return [Array<String>] the filenames missing from the feed
    attr_reader :filenames

    # @param filenames [Array<String>] the filenames missing from the feed
    def initialize(filenames)
      @filenames = filenames
      super("Required files missing from zip file: #{filenames.join(', ')}")
    end
  end

  # Raised when a value is repeated in a column marked as
  # {Config::Column#unique? unique}, if the +check_unique+ setting is +:raise+.
  #
  # Line numbers count the header row as line 1, and each row as one line, even
  # if a quoted value in it contains line breaks.
  class DuplicateValueError < FileReaderError
    # @return [String] the name of the file containing the duplicate
    attr_reader :filename

    # @return [Symbol] the name of the column containing the duplicate
    attr_reader :column

    # @return [String] the duplicated value
    attr_reader :value

    # @return [Integer] the line number of the duplicate
    attr_reader :line

    # @return [Integer] the line number where the value first appeared
    attr_reader :first_line

    # @param filename [String] the name of the file containing the duplicate
    # @param column [Symbol] the name of the column containing the duplicate
    # @param value [String] the duplicated value
    # @param line [Integer] the line number of the duplicate
    # @param first_line [Integer] the line number where the value first
    #   appeared
    def initialize(filename:, column:, value:, line:, first_line:)
      @filename = filename
      @column = column
      @value = value
      @line = line
      @first_line = first_line
      super("#{filename}: duplicate #{column} #{value.inspect} on line #{line} (first seen on line #{first_line})")
    end
  end

  # Classes which configure the feeds GtfsReader reads, and how it reads them.
  module Config
    # Raised when a {Source} is configured incorrectly.
    class SourceDefinitionError < GtfsError; end

    # Raised when a {FileDefinition} is configured incorrectly.
    class FileDefinitionError < GtfsError; end
  end
end
