# frozen_string_literal: true

require_relative 'configuration'
require_relative 'feed'

# Reads GTFS (General Transit Feed Specification) feeds.
#
# @example Reading a feed once
#   GtfsReader.open('google_transit.zip') do |feed|
#     feed.each(:stops) { |stop| puts stop[:stop_name] }
#   end
#
# @example Configuring sources to read
#   GtfsReader.configure do |config|
#     config.source(:halifax) do |source|
#       source.url = 'https://example.com/halifax.zip'
#       source.on(:stops) { |stop| puts stop[:stop_name] }
#     end
#   end
#   GtfsReader.update(:halifax)
module GtfsReader
  class << self
    # @return [Configuration] the default configuration, used by
    #   {GtfsReader.update} and {GtfsReader.update_all}
    def config
      @config ||= Configuration.new
    end

    # Configure the default {Configuration}.
    #
    # @yieldparam config [Configuration] the default configuration
    # @return [Configuration] the default configuration
    def configure
      yield config if block_given?
      config
    end

    # Discard the default {Configuration}, replacing it with a new one.
    #
    # @return [void]
    def reset_config!
      @config = nil
    end

    # Read a source from the default {Configuration}.
    #
    # @param name [Symbol] the name of the source
    # @return [void]
    # @raise (see Configuration#update)
    def update(name)
      config.update(name)
    end

    # Read every source in the default {Configuration}.
    #
    # @return [void]
    # @raise (see Configuration#update_all)
    def update_all
      config.update_all
    end

    # Open a feed. See {Feed.open}.
    #
    # @param location (see Feed#initialize)
    # @param feed_definition (see Feed#initialize)
    # @param http (see Feed#initialize)
    # @yieldparam feed [Feed] the open feed
    # @return [Feed, Object] the feed, or the block's result
    def open(location, feed_definition: default_feed_definition, http: config.http, &)
      Feed.open(location, feed_definition:, http:, &)
    end

    # @return [Config::FeedDefinition] the frozen definition of every file in
    #   the GTFS reference. Use {Config::FeedDefinition#customize} to extend
    #   it.
    def default_feed_definition
      Config::Defaults::FEED_DEFINITION
    end
  end
end
