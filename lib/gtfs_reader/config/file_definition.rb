# frozen_string_literal: true

require_relative 'column'

module GtfsReader
  module Config
    # Describes a single file in a {FeedDefinition GTFS feed}, and the
    # {Column columns} it is expected to contain.
    #
    # @example
    #   GtfsReader::Config::FileDefinition.new(:stops, required: true) do |file|
    #     file.col :stop_id, required: true, unique: true
    #     file.col :location_type, &file.output_map({ station: '1' }, :stop)
    #   end
    class FileDefinition
      # Creates a parser which maps a column's known raw values to other
      # values.
      #
      # @example
      #   file.col :route_type, &file.output_map({ bus: '3', ferry: '4' }, :unknown)
      #
      # @param reverse_map [Hash{Object => String}] a map of output values to
      #   the raw input value they represent. It's "reversed" so it reads like
      #   a list of labels: +{ bus: '3', ferry: '4' }+.
      # @param default [Object] the value to return for unmapped input
      # @return [Proc] a parser which takes a raw value and returns its mapped
      #   value, or +default+
      # @raise [FileDefinitionError] if two outputs map from the same input
      def self.output_map(reverse_map, default = nil)
        if reverse_map.values.uniq.length != reverse_map.values.length
          raise FileDefinitionError, "Duplicate values given: #{reverse_map}"
        end

        map = reverse_map.invert.freeze
        ->(value) { map.fetch(value, default) }
      end

      # @return [Symbol] the name of the file, without its +.txt+ extension
      attr_reader :name

      # @param name [Symbol] the name of the file within the feed, without its
      #   +.txt+ extension
      # @param opts [Hash] options describing the file
      # @option opts [Boolean] :required (false) if this file is required to
      #   be in the feed
      # @yieldparam file [FileDefinition] the new definition, to define its
      #   columns
      def initialize(name, **opts)
        @name = name
        @columns = {}
        @opts = { required: false }.merge(opts)
        yield self if block_given?
      end

      # @return [Boolean] if this file is required to be in the feed
      def required?
        @opts[:required] ? true : false
      end

      # @return [String] the filename of this file within the GTFS feed
      def filename
        "#{name}.txt"
      end

      # @param name [Symbol] the name of a column
      # @return [Column, nil] the column with the given name
      def [](name)
        @columns[name]
      end

      # @return [Array<Column>] all of the columns, in the order they were
      #   defined
      def columns
        @columns.values
      end

      # @return [Array<Symbol>] the names of all of the columns
      def column_names
        @columns.keys
      end

      # @return [Array<Column>] the columns required to appear in this file
      def required_columns
        columns.select(&:required?)
      end

      # @return [Array<Column>] the columns not required to appear in this file
      def optional_columns
        columns.reject(&:required?)
      end

      # @return [Array<Column>] the columns whose values are expected to be
      #   unique among all rows. This is only checked if the +check_unique+
      #   setting is enabled.
      def unique_columns
        columns.select(&:unique?)
      end

      # Defines a column with the given name, or changes the existing column
      # of that name.
      #
      # When the column already exists, its options are left unchanged, but
      # its parser is replaced if a block is given.
      #
      # @param name [Symbol] the name of the column
      # @param opts (see Column#initialize)
      # @option opts (see Column#initialize)
      # @yield (see Column#initialize)
      # @yieldparam (see Column#initialize)
      # @return [Column] the column
      # @raise [FrozenError] if this definition is frozen
      def col(name, **opts, &parser)
        raise FrozenError.new("can't modify frozen #{self.class}: #{filename}", receiver: self) if frozen?

        if (column = @columns[name])
          column.parser = parser if parser
          return column
        end

        @columns[name] = Column.new(name, **opts, &parser)
      end

      # Creates a parser which maps a column's known raw values to other
      # values. The same as {FileDefinition.output_map}, for convenience
      # within a definition's block.
      #
      # @param reverse_map [Hash{Object => String}] a map of output values to
      #   the raw input value they represent
      # @param default [Object] the value to return for unmapped input
      # @return [Proc] the parser
      # @raise [FileDefinitionError] if two outputs map from the same input
      def output_map(reverse_map, default = nil)
        self.class.output_map(reverse_map, default)
      end

      # Freeze this definition and its columns.
      # @return [self]
      def freeze
        @columns.each_value(&:freeze).freeze
        @opts.freeze
        super
      end

      private

      # Copy the columns too, so the copy can be changed independently.
      def initialize_copy(source)
        super
        @opts = @opts.dup
        @columns = @columns.transform_values(&:dup)
      end
    end
  end
end
