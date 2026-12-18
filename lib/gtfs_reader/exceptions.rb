# frozen_string_literal: true

module GtfsReader
  # The base class of every error raised by GtfsReader.
  class GtfsError < StandardError; end

  # Raised when a remote feed cannot be downloaded.
  class HttpError < GtfsError; end

  # Raised by {Configuration#update} when asked to update a source that has
  # not been configured.
  class UnknownSourceError < GtfsError; end

  # Raise this from a {Config::Source#before} callback (or anywhere else during
  # an update) to skip the source without treating it as a failure. Typically
  # used when the feed's identifier shows it has already been imported.
  # Returning +false+ from the callback does the same.
  class SkipSourceError < GtfsError; end

  # Raised when a column parser refers, directly or indirectly, to its own
  # column.
  class ParserRecursionError < GtfsError; end

  # The base class of errors raised while reading the contents of a feed.
  class FileReaderError < GtfsError; end

  # Raised by {Feed#open_file} when asked for a file which the feed doesn't
  # contain.
  class MissingFileError < FileReaderError; end

  # Raised when a column's parser can't parse a value, like +"north"+ in a
  # column of numbers.
  #
  # Parsers raise it with only a reason; {FileRow} adds the file, column, and
  # line of the value.
  class InvalidValueError < FileReaderError
    # @return [String] why the value is invalid
    attr_reader :reason

    # @return [String, nil] the name of the file containing the value
    attr_reader :filename

    # @return [Symbol, nil] the column containing the value
    attr_reader :column

    # @return [Integer, nil] the line of the row containing the value,
    #   counting the header row as line 1
    attr_reader :line

    # @param reason [String] why the value is invalid
    # @param filename [String, nil] the name of the file containing the value
    # @param column [Symbol, nil] the column containing the value
    # @param line [Integer, nil] the line of the row containing the value
    def initialize(reason = 'invalid value', filename: nil, column: nil, line: nil)
      @reason = reason
      @filename = filename
      @column = column
      @line = line
      super(filename ? "#{filename}: invalid #{column} on line #{line}: #{reason}" : reason)
    end

    # @return [Boolean] if the error says where the value is
    def located?
      !filename.nil?
    end

    # @param filename [String] the name of the file containing the value
    # @param column [Symbol] the column containing the value
    # @param line [Integer] the line of the row containing the value
    # @return [InvalidValueError] a copy of this error, saying where the
    #   value is
    def locate(filename:, column:, line:)
      self.class.new(reason, filename:, column:, line:)
    end
  end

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
