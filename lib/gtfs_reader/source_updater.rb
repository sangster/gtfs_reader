# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require 'zip'

require_relative 'file_reader'
require_relative 'http'

module GtfsReader
  # Reads a single {Config::Source}: fetches its zip file, checks that the
  # expected files and columns are present, and passes each file's rows to the
  # source's handlers.
  #
  # Most users won't use this class directly; see {GtfsReader.update}.
  #
  # @example
  #   updater = SourceUpdater.new(:my_city, GtfsReader.config.sources[:my_city])
  #   updater.update
  class SourceUpdater
    # @return [Symbol] the name of the source
    attr_reader :name

    # @param name [Symbol] the name of the source
    # @param source [Config::Source] the source to read
    # @param parse [Boolean] if values should be parsed by their column's
    #   parser. Otherwise, handlers receive raw +String+ values.
    # @param hash [Boolean] if rows should be given to handlers as a +Hash+,
    #   rather than an +Array+
    # @param http [#download, #head] the HTTP client used to fetch remote
    #   feeds. To use another HTTP library, give an object which implements
    #   the same two methods as {Http}:
    #
    #   - +download(url, io)+ writes the body of +url+ to +io+.
    #   - +head(url)+ sends a +HEAD+ request to +url+, and returns an object
    #     whose +#[]+ gives the value of a response header, by its lowercase
    #     name, or +nil+ if it is absent.
    #
    #   Both should follow redirects, and raise {HttpError} if the request
    #   fails.
    # @param check_unique [false, :warn, :raise] whether to check that the
    #   values of {Config::Column#unique? unique} columns are not repeated,
    #   before any rows are given to the handlers. See {#check_unique_values}.
    # @raise [ArgumentError] if +check_unique+ is invalid
    def initialize(name, source, parse: true, hash: false, http: Http.new, check_unique: false) # rubocop:disable Metrics/ParameterLists
      UniqueValueCheck.enabled?(check_unique) # Fail early on an invalid mode

      @name = name
      @source = source
      @parse = parse
      @hash = hash
      @http = http
      @check_unique = check_unique
      @extracted = {}
      @found_files = []
    end

    # Perform every step of the update, in order, cleaning up afterwards.
    #
    # @return [void]
    # @raise [SkipSourceError] if the source's {Config::Source#before} callback
    #   returns +false+, or raises it itself
    # @raise [RequiredFilenamesMissing] (see #check_files)
    # @raise [RequiredColumnsMissing] (see #check_columns)
    # @raise [DuplicateValueError] (see #check_unique_values)
    def update
      before_callbacks
      download_source
      check_files
      check_columns
      check_unique_values
      process_files
    ensure
      close
    end

    # Call the source's {Config::Source#before} callback, if it has one, with
    # an identifier for the current version of the feed.
    #
    # @return [void]
    # @raise [SkipSourceError] if the callback returns +false+
    def before_callbacks
      callback = @source.before or return
      return unless callback.call(fetch_data_set_identifier) == false

      raise SkipSourceError, 'before callback returned false'
    end

    # Fetch the feed's zip file and extract the files named in the feed
    # definition to a temporary directory.
    #
    # @return [void]
    def download_source
      Log.debug { "         Reading #{Log.color(@source.location, :green)}" }
      extract_files(zip_path)
      Log.debug { "Finished reading #{Log.color(@source.location, :green)}" }
    end

    # Delete the temporary files created while reading the feed.
    #
    # @return [void]
    def close
      FileUtils.remove_entry(@tmpdir) if @tmpdir
      @tmpdir = nil
      @extracted = {}
    end

    # Check which of the feed definition's required and optional files are
    # present in the feed.
    #
    # @return [void]
    # @raise [RequiredFilenamesMissing] if the feed lacks a file which is
    #   marked as required in the {Config::FeedDefinition}
    def check_files
      Log.info { Log.color('required files', :magenta) }
      missing = log_files(feed_definition.required_files, :green, :red)
      raise RequiredFilenamesMissing, missing unless missing.empty?

      Log.info { Log.color('optional files', :cyan) }
      log_files(feed_definition.optional_files, :cyan, :light_yellow)

      @found_files = feed_definition.files.select { |file| @extracted.key?(file.filename) }
    end

    # Check that every file in the feed has its required columns.
    #
    # @return [void]
    # @raise [RequiredColumnsMissing] if a file lacks a column which is marked
    #   as required in its {Config::FileDefinition}
    def check_columns
      @found_files.each do |file|
        open_file(file) { |io| FileReader.new(io, file, validate: true) }
      end
    end

    # Check that the values of every file's {Config::Column#unique? unique}
    # columns are not repeated, if the +check_unique+ option is enabled. This
    # reads each file which has unique columns in full, but doesn't parse its
    # values.
    #
    # @return [void]
    # @raise [DuplicateValueError] if a value is repeated and +check_unique+ is
    #   +:raise+. If it is +:warn+, each repeated value is logged instead.
    def check_unique_values
      return unless UniqueValueCheck.enabled?(@check_unique)

      @found_files.reject { |file| file.unique_columns.empty? }.each do |file|
        Log.info { "Checking unique values in #{Log.color(file.filename, :cyan)}..." }
        open_file(file) do |io|
          reader = FileReader.new(io, file, parse: false, check_unique: @check_unique)
          nil while reader.shift
        end
      end
    end

    # Pass the rows of every file in the feed to the source's handler for that
    # file. Files without a handler are skipped.
    #
    # @return [void]
    def process_files
      @found_files.each do |file|
        if @source.handlers.handler?(file.name)
          process_file(file)
        else
          Log.info { "Skipping #{Log.color(file.filename, :yellow)} (no handler)" }
        end
      end
    end

    private

    def feed_definition
      @source.feed_definition
    end

    def tmpdir
      @tmpdir ||= Dir.mktmpdir('gtfs_reader')
    end

    # @return [String] the path to the feed's zip file, downloading it first
    #   if the source is remote
    def zip_path
      return @source.path if @source.path
      raise Config::SourceDefinitionError, "Source #{name} must specify a path or url" unless @source.url

      File.join(tmpdir, 'feed.zip').tap do |path|
        File.open(path, 'wb') { |io| @http.download(@source.url, io) }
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

          dest = File.join(tmpdir, filename)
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

    def open_file(file, &)
      File.open(@extracted.fetch(file.filename), 'r:bom|utf-8', &)
    end

    def process_file(file)
      Log.info { "Reading file #{Log.color(file.filename, :cyan)}..." }
      open_file(file) do |io|
        reader = FileReader.new(io, file, parse: @parse, hash: @hash)
        @source.handlers.handle_file(file.name, reader)
      end
    end

    # Log which of the expected files were found in the feed.
    # @return [Array<String>] the filenames of the missing files
    def log_files(files, found_color, missing_color)
      width = feed_definition.files.map { |f| f.filename.length }.max
      files.map(&:filename).reject do |filename|
        found = @extracted.key?(filename)
        mark = found ? Log.color('✔', found_color) : Log.color('✘', missing_color)
        Log.info { "#{filename.rjust(width)} [#{mark}]" }
        found
      end
    end

    # @return [String] an identifier for the current version of the feed
    def fetch_data_set_identifier
      if @source.url
        fetch_data_set_identifier_from_url
      elsif @source.path
        "#{@source.path}-#{File.mtime(@source.path)}"
      else
        raise Config::SourceDefinitionError, "Source #{name} must specify a path or url"
      end
    end

    # Identify the remote feed by a header from a +HEAD+ request, in order of
    # preference:
    #
    # 1. +ETag+
    # 2. +Last-Modified+
    # 3. +Content-Length+ (different feeds of the same size will look the same)
    # 4. the current time (every feed will look different)
    def fetch_data_set_identifier_from_url
      response = @http.head(@source.url)
      etag = response['etag'] and return etag

      Log.info { "No ETag supplied with: #{@source.url}" }
      response['last-modified'] || response['content-length'] || Time.now.to_s
    end
  end
end
