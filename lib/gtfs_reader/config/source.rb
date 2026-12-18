# frozen_string_literal: true

require_relative 'feed_definition'
require_relative 'defaults/gtfs_feed_definition'
require_relative '../feed_handler'
require_relative '../bulk_feed_handler'

module GtfsReader
  module Config
    # A single source of GTFS data: where to find a feed, how it is structured,
    # and what to do with each of its rows.
    #
    # Sources are usually created via {Sources}, inside {GtfsReader.config}.
    #
    # @example
    #   GtfsReader.config do
    #     sources do
    #       my_city do
    #         url 'https://example.com/gtfs.zip'
    #         before { |id| puts "Reading feed #{id}" }
    #         handlers do
    #           stops { |row| puts row[:stop_name] }
    #         end
    #       end
    #     end
    #   end
    class Source
      # @return [Symbol] the name of this source
      attr_reader :name

      # @param name [Symbol] the name of this source
      def initialize(name)
        @name = name
        @feed_definition = Defaults::FEED_DEFINITION
        @feed_handler = FeedHandler.new { nil }
        @title = nil
        @url = nil
        @path = nil
        @before = nil
      end

      # @param title [String, nil] if given, used as the title of this source
      # @return [String, nil] the human-readable title of this source
      def title(title = nil)
        @title = title unless title.nil?
        @title
      end

      # The URL of a remote feed. Mutually exclusive with {#path}.
      #
      # @param url [String, nil] if given, used as the URL of this source's zip
      #   file. Only +http+ and +https+ URLs are supported.
      # @return [String, nil] the URL of this source's zip file
      # @raise [SourceDefinitionError] if a {#path} has already been given
      def url(url = nil)
        unless url.nil?
          raise SourceDefinitionError, 'path already specified' if @path

          @url = url
        end
        @url
      end

      # The path to a feed on the local filesystem. Mutually exclusive with
      # {#url}.
      #
      # @param path [String, nil] if given, used as the path of this source's
      #   zip file
      # @return [String, nil] the path of this source's zip file
      # @raise [SourceDefinitionError] if a {#url} has already been given
      def path(path = nil)
        unless path.nil?
          raise SourceDefinitionError, 'url already specified' if @url

          @path = path
        end
        @path
      end

      # @return [String, nil] the {#url} or {#path} used as the GTFS source
      def location
        url || path
      end

      # Get, or set, a block to call before the source is read.
      #
      # @yieldparam identifier [String] a string which identifies this version
      #   of the feed: the HTTP +ETag+ (or a fallback) for a {#url}, or the path
      #   and modification time for a {#path}. Use it to avoid processing the
      #   same feed twice.
      # @yieldreturn [Object] +false+ to skip this source. Raising
      #   {GtfsReader::SkipSourceError} also skips the source, with a message.
      # @return [Proc, nil] the block
      def before(&block)
        @before = block if block
        @before
      end

      # Get, or replace, the definition of the files and columns in this
      # source's feed. Defaults to {Defaults::FEED_DEFINITION}.
      #
      # @yield a block +instance_exec+ed on a new {FeedDefinition}, which
      #   replaces the current one
      # @yieldparam feed [FeedDefinition] the new definition
      # @return [FeedDefinition] the feed definition
      def feed_definition(&)
        @feed_definition = FeedDefinition.new.tap { |feed| feed.instance_exec(feed, &) } if block_given?
        @feed_definition
      end

      # Get, or replace, the handlers which receive the rows read from this
      # source's files.
      #
      # @example Row-by-row handlers
      #   handlers do
      #     stops { |row| Stop.create!(row) }
      #   end
      #
      # @example Bulk handlers, with an argument passed to the block
      #   handlers(Stop, bulk: 1000) do |model|
      #     stops do
      #       bulk { |rows, count, total, columns| model.insert_all(rows) }
      #     end
      #   end
      #
      # @param args [Array] arguments passed to the block
      # @param bulk [Integer, nil] if given, rows are given to the handlers in
      #   batches of up to this many rows. See {BulkFeedHandler}.
      # @yield a block, +instance_exec+ed on a DSL where each method call
      #   defines a handler for the file of the same name
      # @return [FeedHandler, BulkFeedHandler] the handler
      def handlers(*args, bulk: nil, &)
        if block_given?
          @feed_handler = bulk ? BulkFeedHandler.new(bulk, args, &) : FeedHandler.new(args, &)
        end
        @feed_handler
      end
    end
  end
end
