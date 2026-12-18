# frozen_string_literal: true

require_relative 'file_definition'

module GtfsReader
  module Config
    # Describes a GTFS feed and the {FileDefinition files} it is expected to
    # provide.
    #
    # @example A new definition
    #   GtfsReader::Config::FeedDefinition.new do |feed|
    #     feed.file :agency, required: true do |file|
    #       file.col :agency_name, required: true
    #     end
    #   end
    #
    # @example Extending the default definition
    #   GtfsReader.default_feed_definition.customize do |feed|
    #     feed.file(:stops) { |file| file.col :municipality }
    #   end
    #
    # @see Defaults::FEED_DEFINITION
    class FeedDefinition
      # @yieldparam feed [FeedDefinition] the new definition, to define its
      #   files
      def initialize
        @file_definitions = {}
        yield self if block_given?
      end

      # @param name [Symbol] the name of a file, without its extension
      # @return [FileDefinition, nil] the definition of the named file
      def [](name)
        @file_definitions[name]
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

      # Defines a file in the feed, or changes the existing definition of the
      # named file.
      #
      # When the file is already defined, its options are left unchanged.
      #
      # @param name [Symbol] the name of this file within the feed, without
      #   its file extension (like +.txt+)
      # @param opts (see FileDefinition#initialize)
      # @option opts (see FileDefinition#initialize)
      # @yieldparam file [FileDefinition] the file's definition, to define its
      #   columns
      # @return [FileDefinition] the file's definition
      # @raise [FrozenError] if this definition is frozen
      def file(name, **opts)
        raise FrozenError.new("can't modify frozen #{self.class}", receiver: self) if frozen?

        definition = @file_definitions[name] ||= FileDefinition.new(name, **opts)
        yield definition if block_given?
        definition
      end

      # Returns a copy of this definition, changed by the given block. This is
      # how to extend a frozen definition, like the default one.
      #
      # @yieldparam feed [FeedDefinition] the copy, to change
      # @return [FeedDefinition] the copy, which is not frozen
      def customize
        dup.tap { |copy| yield copy if block_given? }
      end

      # Freeze this definition, its files, and their columns.
      # @return [self]
      def freeze
        @file_definitions.each_value(&:freeze).freeze
        super
      end

      private

      # Copy the files too, so the copy can be changed independently.
      def initialize_copy(source)
        super
        @file_definitions = @file_definitions.transform_values(&:dup)
      end
    end
  end
end
