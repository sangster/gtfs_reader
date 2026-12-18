# frozen_string_literal: true

require_relative 'feed_definition'
require_relative 'defaults/gtfs_feed_definition'
require_relative '../handlers'

module GtfsReader
  module Config
    # A GTFS feed to read, where to find it, and how to handle its files.
    #
    # @example
    #   config.source(:halifax) do |source|
    #     source.title = 'Halifax Transit'
    #     source.url = 'https://example.com/halifax.zip'
    #
    #     source.before { |identifier| !ImportedFeed.exists?(identifier:) }
    #
    #     source.on(:stops) { |stop| puts stop[:stop_name] }
    #     source.on_batch(:trips, size: 500) { |batch| Trip.insert_all(batch.rows) }
    #   end
    #
    # @see Configuration#source
    class Source
      # The default number of rows in each batch given to an {#on_batch}
      # handler.
      DEFAULT_BATCH_SIZE = 1_000

      # @return [Symbol] the name of the source
      attr_reader :name

      # @return [String, nil] a human-readable name for the source
      attr_accessor :title

      # @return [String, nil] the URL of the feed's zip file
      attr_reader :url

      # @return [String, nil] the path of the feed's zip file on the local
      #   filesystem
      attr_reader :path

      # @return [FeedDefinition] the definition of the files and columns to
      #   read. Defaults to {Defaults::FEED_DEFINITION}.
      attr_reader :feed_definition

      # @return [Proc, nil] the callback given to {#before}
      attr_reader :before_callback

      # @param name [Symbol] the name of the source
      def initialize(name)
        @name = name
        @feed_definition = Defaults::FEED_DEFINITION
        @handlers = {}
        @title = nil
        @url = nil
        @path = nil
        @before_callback = nil
      end

      # @param url [String] the URL of the feed's zip file
      # @raise [SourceDefinitionError] if a {#path} has already been given
      def url=(url)
        raise SourceDefinitionError, "Source #{name} already has a path" if @path

        @url = url
      end

      # @param path [String, Pathname] the path of the feed's zip file
      # @raise [SourceDefinitionError] if a {#url} has already been given
      def path=(path)
        raise SourceDefinitionError, "Source #{name} already has a url" if @url

        @path = path&.to_s
      end

      # @return [String, nil] the {#url} or {#path} of the feed's zip file
      def location
        url || path
      end

      # Set the feed definition used to read this source.
      #
      # @example
      #   source.feed_definition = GtfsReader.default_feed_definition.customize do |feed|
      #     feed.file(:stops) { |file| file.col :municipality }
      #   end
      #
      # @param definition [FeedDefinition]
      # @raise [SourceDefinitionError] if a handler has already been defined
      #   for a file which isn't in the new definition
      def feed_definition=(definition)
        unknown = @handlers.keys.reject { |file| definition[file] }
        unless unknown.empty?
          raise SourceDefinitionError,
                "Handlers are defined for files not in the feed definition: #{unknown.join(', ')}"
        end

        @feed_definition = definition
      end

      # Set a callback to be called before the source is read, to decide
      # whether to read it.
      #
      # The callback is given an identifier for the current version of the
      # feed: its +ETag+, +Last-Modified+, or +Content-Length+ header, for a
      # remote feed, or its path and modification time for a local one. If
      # the callback returns +false+, or raises {SkipSourceError}, the source
      # is skipped.
      #
      # @yieldparam identifier [String] identifies the current version of the
      #   feed
      # @yieldreturn [Boolean] +false+ to skip the source
      # @return [Proc] the callback
      # @raise [ArgumentError] if no block is given
      def before(&block)
        raise ArgumentError, 'no block given' unless block

        @before_callback = block
      end

      # Handle each row of a file, one at a time.
      #
      # Defining a handler for a file replaces any earlier handler for it.
      # Files without a handler are not read.
      #
      # @param file [Symbol] the name of the file, without its extension
      # @param as [:hash, :array] if rows are a +Hash+ of column names to
      #   values, or an +Array+ of values in the order of the file's columns
      # @param parse [Boolean] if values are parsed by their column's parser.
      #   Otherwise, they are the file's raw +String+ values.
      # @yieldparam row [Hash, Array] a row of the file
      # @return [void]
      # @raise [ArgumentError] if the file isn't in the {#feed_definition}, an
      #   option is invalid, or no block is given
      def on(file, as: :hash, parse: true, &block)
        add_handler(file, block) do
          Handlers::RowHandler.new(callback: block, format: Handlers.check_format(as), parse:)
        end
      end

      # Handle the rows of a file in batches. Useful for inserting rows into
      # a database in bulk.
      #
      # Defining a handler for a file replaces any earlier handler for it.
      # Files without a handler are not read.
      #
      # @example
      #   source.on_batch(:stops, size: 500) do |batch|
      #     Stop.import(batch.columns, batch.rows)
      #     puts "Imported #{batch.total} stops"
      #   end
      #
      # @param file [Symbol] the name of the file, without its extension
      # @param size [Integer] the most rows in each batch
      # @param as [:array, :hash] if rows are an +Array+ of values in the
      #   order of {Batch#columns}, or a +Hash+ of column names to values
      # @param parse [Boolean] if values are parsed by their column's parser.
      #   Otherwise, they are the file's raw +String+ values.
      # @yieldparam batch [Batch] a batch of rows from the file
      # @return [void]
      # @raise [ArgumentError] if the file isn't in the {#feed_definition}, an
      #   option is invalid, or no block is given
      def on_batch(file, size: DEFAULT_BATCH_SIZE, as: :array, parse: true, &block)
        add_handler(file, block) do
          unless size.is_a?(Integer) && size.positive?
            raise ArgumentError,
                  "size must be a positive Integer, not #{size.inspect}"
          end

          Handlers::BatchHandler.new(callback: block, size:, format: Handlers.check_format(as), parse:)
        end
      end

      # @param file [Symbol] the name of a file, without its extension
      # @return [Handlers::RowHandler, Handlers::BatchHandler, nil] the
      #   file's handler
      def handler(file)
        @handlers[file]
      end

      # @return [Hash{Symbol => Handlers::RowHandler, Handlers::BatchHandler}]
      #   the handlers, by the name of their file
      def handlers
        @handlers.dup.freeze
      end

      private

      def add_handler(file, block)
        raise ArgumentError, 'no block given' unless block
        raise ArgumentError, "#{file.inspect} is not a file in #{name}'s feed definition" unless feed_definition[file]

        @handlers[file] = yield
        nil
      end
    end
  end
end
