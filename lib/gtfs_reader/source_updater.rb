# frozen_string_literal: true

require_relative 'feed'
require_relative 'http'

module GtfsReader
  # Reads a single {Config::Source}: decides whether to read it, opens its
  # {Feed}, checks that the expected files and columns are present, and gives
  # each file's rows to its handler.
  #
  # Most users won't use this class directly; see {Configuration#update}.
  #
  # @example
  #   GtfsReader::SourceUpdater.new(GtfsReader.config.source(:halifax)).update
  class SourceUpdater
    # @return [Config::Source] the source to read
    attr_reader :source

    # @param source [Config::Source] the source to read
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
    #   before any rows are given to the handlers. See {Feed#validate}.
    # @raise [ArgumentError] if +check_unique+ is invalid
    def initialize(source, http: Http.new, check_unique: false)
      UniqueValueCheck.enabled?(check_unique) # Fail early on an invalid mode

      @source = source
      @http = http
      @check_unique = check_unique
    end

    # Read the source.
    #
    # @return [void]
    # @raise [SkipSourceError] if the source's {Config::Source#before}
    #   callback returns +false+, or raises it itself
    # @raise [Config::SourceDefinitionError] if the source has no url or path
    # @raise (see Feed#initialize)
    # @raise (see Feed#validate)
    # @raise [InvalidValueError] if a value can't be parsed
    def update
      raise Config::SourceDefinitionError, "Source #{source.name} must have a path or url" unless source.location

      check_before_callback
      Feed.open(source.location, feed_definition: source.feed_definition, http: @http) do |feed|
        feed.validate(check_unique: @check_unique)
        process_files(feed)
      end
    end

    private

    def check_before_callback
      callback = source.before_callback or return
      return unless callback.call(data_set_identifier) == false

      raise SkipSourceError, 'before callback returned false'
    end

    def process_files(feed)
      feed.files.each do |file|
        handler = source.handler(file.name)
        unless handler
          Log.info { "Skipping #{Log.color(file.filename, :yellow)} (no handler)" }
          next
        end

        Log.info { "Reading file #{Log.color(file.filename, :cyan)}..." }
        feed.open_file(file.name, **handler.reader_options) { |reader| handler.call(reader) }
      end
    end

    # @return [String] an identifier for the current version of the feed
    def data_set_identifier
      source.url ? remote_identifier : "#{source.path}-#{File.mtime(source.path)}"
    end

    # Identify the remote feed by a header from a +HEAD+ request, in order of
    # preference:
    #
    # 1. +ETag+
    # 2. +Last-Modified+
    # 3. +Content-Length+ (different feeds of the same size will look the same)
    # 4. the current time (every feed will look different)
    def remote_identifier
      response = @http.head(source.url)
      etag = response['etag'] and return etag

      Log.info { "No ETag supplied with: #{source.url}" }
      response['last-modified'] || response['content-length'] || Time.now.to_s
    end
  end
end
