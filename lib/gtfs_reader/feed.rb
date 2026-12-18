# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require 'zip'

require_relative 'config/defaults/gtfs_feed_definition'
require_relative 'file_reader'
require_relative 'handlers'
require_relative 'http'

module GtfsReader
  # A GTFS feed: a zip file of CSV files, read according to a
  # {Config::FeedDefinition}.
  #
  # When opened, the files named in the definition are extracted to a
  # temporary directory, which is deleted when the feed is closed. A remote
  # feed is downloaded first.
  #
  # @example Reading a file
  #   GtfsReader::Feed.open('google_transit.zip') do |feed|
  #     feed.each(:stops) { |stop| puts stop[:stop_name] }
  #   end
  #
  # @example Rows as an Enumerator
  #   GtfsReader::Feed.open('https://example.com/gtfs.zip') do |feed|
  #     buses = feed.each(:routes).lazy.select { |route| route[:route_type] == :bus }
  #     buses.first(5)
  #   end
  class Feed
    # Matches the locations of remote feeds.
    URL_PATTERN = %r{\Ahttps?://}i

    # Open a feed. Given a block, the feed is yielded and closed afterwards;
    # otherwise it is returned, and must be closed by the caller.
    #
    # @param location (see #initialize)
    # @param feed_definition (see #initialize)
    # @param http (see #initialize)
    # @yieldparam feed [Feed] the open feed
    # @return [Feed, Object] the feed, or the block's result
    # @raise (see #initialize)
    def self.open(location, feed_definition: Config::Defaults::FEED_DEFINITION, http: Http.new)
      feed = new(location, feed_definition:, http:)
      return feed unless block_given?

      begin
        yield feed
      ensure
        feed.close
      end
    end

    # @return [String] the path or URL of the feed's zip file
    attr_reader :location

    # @return [Config::FeedDefinition] the definition used to read the feed
    attr_reader :feed_definition

    # @param location [String, Pathname] the path of the feed's zip file, or
    #   an +http+ or +https+ URL to download it from
    # @param feed_definition [Config::FeedDefinition] the files and columns
    #   to read
    # @param http [#download] the HTTP client used to download a remote feed.
    #   See {Http}.
    # @raise [HttpError] if a remote feed can't be downloaded
    # @raise [Zip::Error] if the file isn't a valid zip file
    def initialize(location, feed_definition: Config::Defaults::FEED_DEFINITION, http: Http.new)
      @location = location.to_s
      @feed_definition = feed_definition
      @http = http
      @tmpdir = Dir.mktmpdir('gtfs_reader')
      @extracted = {}

      begin
        extract_files(zip_path)
      rescue StandardError
        close
        raise
      end
    end

    # @return [Boolean] if the feed is remote, and was downloaded
    def remote?
      URL_PATTERN.match?(location)
    end

    # @return [Array<Config::FileDefinition>] the definitions of the files
    #   which are in the feed, in the order they are defined
    def files
      feed_definition.files.select { |file| @extracted.key?(file.filename) }
    end

    # @param name [Symbol] the name of a file, without its extension
    # @return [Boolean] if the feed contains the named file
    def file?(name)
      definition = feed_definition[name] or return false
      @extracted.key?(definition.filename)
    end

    # Check that the feed has its required files, and they have their
    # required columns, logging what is found at +DEBUG+ level.
    #
    # @param check_unique [false, :warn, :raise] whether to also check that
    #   the values of {Config::Column#unique? unique} columns are not
    #   repeated. Each file with unique columns is read in full, but its
    #   values aren't parsed. See {UniqueValueCheck}.
    # @return [self]
    # @raise [RequiredFilenamesMissing] if the feed lacks a required file
    # @raise [RequiredColumnsMissing] if a file lacks a required column
    # @raise [DuplicateValueError] if +check_unique+ is +:raise+, and a value
    #   is repeated
    # @raise [ArgumentError] if +check_unique+ is invalid
    def validate(check_unique: false)
      check = UniqueValueCheck.enabled?(check_unique)

      check_files
      files.each { |file| open_file(file.name, validate: true) { nil } }
      check_unique_values(check_unique) if check
      self
    end

    # Iterate over the rows of a file.
    #
    # A file which is defined, but not in the feed, has no rows.
    #
    # @param name [Symbol] the name of the file, without its extension
    # @param as [:hash, :array] if rows are a +Hash+ of column names to
    #   values, or an +Array+ of values in the order of the file's columns
    # @param parse [Boolean] if values are parsed by their column's parser.
    #   Otherwise, they are the file's raw +String+ values.
    # @overload each(name, as: :hash, parse: true, &block)
    #   @yieldparam row [Hash, Array] a row of the file
    #   @return [void]
    # @overload each(name, as: :hash, parse: true)
    #   @return [Enumerator] the file's rows. The file is opened each time
    #     the enumerator is iterated.
    # @raise [ArgumentError] if the file isn't in the feed definition
    # @raise [InvalidValueError] if a value can't be parsed
    def each(name, as: :hash, parse: true, &block)
      definition(name)
      Handlers.check_format(as)
      return enum_for(:each, name, as:, parse:) unless block

      return unless file?(name)

      open_file(name, parse:, hash: as == :hash) { |reader| reader.each(&block) }
    end

    # Open a file in the feed for reading.
    #
    # @param name [Symbol] the name of the file, without its extension
    # @param reader_options [Hash] options for the {FileReader}
    # @option reader_options (see FileReader#initialize)
    # @yieldparam reader [FileReader] the file's reader
    # @return [Object] the block's result
    # @raise [ArgumentError] if the file isn't in the feed definition
    # @raise [MissingFileError] if the file isn't in the feed
    def open_file(name, **reader_options)
      file = definition(name)
      path = @extracted[file.filename] or raise MissingFileError, "#{file.filename} is not in #{location}"

      File.open(path, 'r:bom|utf-8') do |io|
        yield FileReader.new(io, file, **reader_options)
      end
    end

    # Delete the feed's temporary files. The feed can't be read afterwards.
    #
    # @return [void]
    def close
      FileUtils.remove_entry(@tmpdir) if @tmpdir && File.exist?(@tmpdir)
      @tmpdir = nil
      @extracted = {}
    end

    # @return [Boolean] if the feed has been closed
    def closed?
      @tmpdir.nil?
    end

    private

    def definition(name)
      feed_definition[name] or raise ArgumentError, "#{name.inspect} is not a file in the feed definition"
    end

    # @return [String] the path to the feed's zip file, downloading it first
    #   if the feed is remote
    def zip_path
      return location unless remote?

      File.join(@tmpdir, 'feed.zip').tap do |path|
        File.open(path, 'wb') { |io| @http.download(location, io) }
      end
    end

    # Extract the files named in the feed definition. Files are matched by
    # name, regardless of any directory they are in within the zip file.
    def extract_files(path)
      wanted = feed_definition.files.to_set(&:filename)

      Zip::File.open(path) do |zip|
        zip_entries(zip).each do |entry|
          filename = File.basename(entry.name)
          next unless wanted.include?(filename) && !@extracted.key?(filename)

          dest = File.join(@tmpdir, filename)
          File.open(dest, 'wb') { |out| IO.copy_stream(entry.get_input_stream, out) }
          @extracted[filename] = dest
        end
      end
    end

    # @return [Array<Zip::Entry>] the zip's files, shallowest first, ignoring
    #   macOS metadata
    def zip_entries(zip)
      zip.entries
         .select(&:file?)
         .reject { |entry| entry.name.start_with?('__MACOSX/') }
         .sort_by { |entry| entry.name.count('/') }
    end

    def check_files
      Log.debug { Log.color('required files', :magenta) }
      missing = log_files(feed_definition.required_files, :green, :red)
      raise RequiredFilenamesMissing, missing unless missing.empty?

      Log.debug { Log.color('optional files', :cyan) }
      log_files(feed_definition.optional_files, :cyan, :light_yellow)
    end

    # Log which of the expected files were found in the feed.
    # @return [Array<String>] the filenames of the missing files
    def log_files(files, found_color, missing_color)
      width = feed_definition.files.map { |f| f.filename.length }.max
      files.map(&:filename).reject do |filename|
        found = @extracted.key?(filename)
        mark = found ? Log.color('✔', found_color) : Log.color('✘', missing_color)
        Log.debug { "#{filename.rjust(width)} [#{mark}]" }
        found
      end
    end

    def check_unique_values(mode)
      files.reject { |file| file.unique_columns.empty? }.each do |file|
        Log.debug { "Checking unique values in #{Log.color(file.filename, :cyan)}..." }
        open_file(file.name, parse: false, check_unique: mode) do |reader|
          nil while reader.shift
        end
      end
    end
  end
end
