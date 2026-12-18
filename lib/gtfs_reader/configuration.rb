# frozen_string_literal: true

require_relative 'config/source'
require_relative 'http'
require_relative 'source_updater'
require_relative 'unique_value_check'

module GtfsReader
  # The settings and {Config::Source sources} used to read GTFS feeds.
  #
  # Most programs use a single configuration, {GtfsReader.config}, set up with
  # {GtfsReader.configure}. Others can be created as needed.
  #
  # @example
  #   config = GtfsReader::Configuration.new
  #   config.verbose = true
  #   config.source(:halifax) do |source|
  #     source.url = 'https://example.com/halifax.zip'
  #     source.on(:stops) { |stop| puts stop[:stop_name] }
  #   end
  #   config.update(:halifax)
  class Configuration
    # @return [Boolean] if progress is logged while reading. Otherwise, only
    #   warnings and errors are logged. Defaults to +false+.
    attr_accessor :verbose

    # @return [false, :warn, :raise] whether to check that the values of
    #   {Config::Column#unique? unique} columns are not repeated, before any
    #   rows are given to handlers. Defaults to +false+. See
    #   {UniqueValueCheck}.
    attr_reader :check_unique

    # @return [#download, #head] the HTTP client used to fetch remote feeds.
    #   Defaults to an {Http}. See {SourceUpdater#initialize} for the methods
    #   it must have.
    attr_accessor :http

    def initialize
      @verbose = false
      @check_unique = false
      @http = Http.new
      @sources = {}
    end

    # @param mode [false, :warn, :raise]
    # @raise [ArgumentError] if +mode+ is invalid
    def check_unique=(mode)
      UniqueValueCheck.enabled?(mode)
      @check_unique = mode || false
    end

    # Define a source, or change an existing one.
    #
    # @param name [Symbol] the name of the source
    # @yieldparam source [Config::Source] the source, to configure
    # @return [Config::Source] the source
    def source(name)
      source = @sources[name] ||= Config::Source.new(name)
      yield source if block_given?
      source
    end

    # @return [Hash{Symbol => Config::Source}] the sources, by name
    def sources
      @sources.dup.freeze
    end

    # Read a source, giving its files' rows to its handlers.
    #
    # @param name [Symbol] the name of the source
    # @return [void]
    # @raise [UnknownSourceError] if no source has the given name
    # @raise (see SourceUpdater#update)
    def update(name)
      source = @sources.fetch(name) { raise UnknownSourceError, "No source named #{name.inspect}" }

      if verbose
        run_update(source)
      else
        Log.quiet { run_update(source) }
      end
    end

    # Read every source, in the order they were defined.
    #
    # @return [void]
    # @raise (see #update)
    def update_all
      @sources.each_key { |name| update(name) }
    end

    private

    def run_update(source)
      Log.info { Log.underline("Updating #{Log.color(source.name, :green)}") }
      SourceUpdater.new(source, http:, check_unique:).update
      Log.info { "Finished updating #{Log.color(source.name, :green)}" }
    rescue SkipSourceError => e
      Log.info do
        message = e.message == e.class.name ? '' : ": #{e.message}"
        "#{Log.color('Skipping', :red)} #{Log.color(source.name, :yellow)}#{message}"
      end
    end
  end
end
