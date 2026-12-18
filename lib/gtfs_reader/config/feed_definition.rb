# frozen_string_literal: true

require_relative 'file_definition'

module GtfsReader
  module Config
    # Describes a GTFS feed and the {FileDefinition files} it is expected to
    # provide.
    #
    # @example
    #   FeedDefinition.new.tap do |feed|
    #     feed.file :agency, required: true do
    #       col :agency_name, required: true
    #     end
    #   end
    #
    # @see Defaults::FEED_DEFINITION
    class FeedDefinition
      def initialize
        @file_definitions = {}
      end

      # @return [Array<FileDefinition>] all of the defined files
      def files
        @file_definitions.values
      end

      # @return [Array<FileDefinition>] the files required to be in the feed
      def required_files
        files.select(&:required?)
      end

      # @return [Array<FileDefinition>] the files not required to be in the
      #   feed
      def optional_files
        files.reject(&:required?)
      end

      # @overload file(name, **opts, &block)
      #   Defines a file in the feed, or adds to an existing definition.
      #
      #   @param name [Symbol] the name of this file within the feed, without
      #     its file extension (like +.txt+)
      #   @param opts (see FileDefinition#initialize)
      #   @option opts (see FileDefinition#initialize)
      #   @yield a block +instance_exec+ed on the {FileDefinition}, to define
      #     its columns
      #   @return [FileDefinition] the file's definition
      #
      # @overload file(name)
      #   @param name [Symbol] the name of the file to return
      #   @return [FileDefinition, nil] the previously defined file with +name+
      def file(name, **opts, &block)
        return @file_definitions[name] unless block

        definition = @file_definitions[name] ||= FileDefinition.new(name, **opts)
        definition.instance_exec(&block)
        definition
      end
    end
  end
end
