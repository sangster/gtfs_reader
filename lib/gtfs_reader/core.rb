# frozen_string_literal: true

require_relative 'configuration'
require_relative 'config/feed_definition'
require_relative 'config/sources'
require_relative 'source_updater'

# Reads General Transit Feed Specification (GTFS) zip files.
#
# Configure the feeds to read with {GtfsReader.config}, then read them with
# {GtfsReader.update} or {GtfsReader.update_all!}.
#
# @see https://gtfs.org/documentation/schedule/reference/
module GtfsReader
  module_function

  # @overload config(*args, &block)
  #   Configure GtfsReader. Subsequent calls modify the same configuration.
  #
  #   @param args [Array] arguments passed to the block, after the
  #     configuration itself
  #   @yield a block +instance_exec+ed on the configuration
  #   @yieldparam config [Configuration] the configuration
  #   @return [Configuration] the configuration
  #
  # @overload config
  #   @return [Configuration] the configuration
  #
  # @raise [ArgumentError] if arguments are given without a block
  # @see Configuration
  def config(*args, &)
    @config ||= create_config

    if block_given?
      @config.instance_exec(@config, *args, &)
    elsif args.any?
      raise ArgumentError, 'arguments given without a block'
    end
    @config
  end

  # Discard the current configuration, so the next call to {config} starts
  # fresh. Mostly useful in tests.
  #
  # @return [void]
  def reset_config!
    @config = nil
  end

  # Read every configured source.
  #
  # @return [void]
  # @see update
  def update_all!
    config.sources.names.each { |name| update(name) }
  end

  # Read the named source, passing its rows to the source's handlers.
  #
  # Unless the +verbose+ setting is on, only warnings and errors are logged
  # while doing so, such as the duplicate values found by
  # +check_unique :warn+.
  #
  # @param name [Symbol] the name of the source to read
  # @return [void]
  # @raise [UnknownSourceError] if no source has the given name
  def update(name)
    if config.verbose
      update_verbosely(name)
    else
      Log.quiet { update_verbosely(name) }
    end
  end

  # Read the named source, logging its progress regardless of the +verbose+
  # setting.
  #
  # @param (see update)
  # @return [void]
  # @raise (see update)
  def update_verbosely(name)
    updater = source_updater(name)

    Log.info { Log.underline("Updating #{Log.color(name, :green)}") }
    updater.update
    Log.info { "Finished updating #{Log.color(name, :green)}" }
  rescue SkipSourceError => e
    Log.info do
      message = e.message == e.class.name ? '' : ": #{e.message}"
      "#{Log.color('Skipping', :red)} #{Log.color(name, :yellow)}#{message}"
    end
  end

  # @param name [Symbol] the name of a source
  # @return [SourceUpdater] an updater for the named source, using the current
  #   configuration
  # @raise [UnknownSourceError] if no source has the given name
  def source_updater(name)
    source = config.sources[name] or raise UnknownSourceError, "No source named '#{name}'"

    SourceUpdater.new(name, source, parse: !config.skip_parsing,
                                    hash: config.return_hashes ? true : false,
                                    check_unique: config.check_unique || false)
  end

  # @return [Configuration] a new configuration, with GtfsReader's settings
  def create_config
    Configuration.new.tap do |cfg|
      cfg.parameter(:verbose, :skip_parsing, :return_hashes, :check_unique)
      cfg.block_parameter(:sources, Config::Sources)
      cfg.block_parameter(:feed_definition, Config::FeedDefinition)
    end
  end
end
