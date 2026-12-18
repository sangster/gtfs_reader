# frozen_string_literal: true

module GtfsReader
  module Config
    # Defines a single column in a {FileDefinition file}.
    class Column
      # A "parser" which simply returns its input. Used by default.
      IDENTITY_PARSER = ->(arg) { arg }

      # @return [Symbol] the name of the column, as it appears in the file's
      #   header row
      attr_reader :name

      # @return [Hash] the options this column was defined with
      attr_reader :options

      # @param name [Symbol] the name of the column
      # @param opts [Hash] options describing the column. Options other than
      #   those listed are kept, and visible in {Column#options} and
      #   {Column#to_s}.
      # @option opts [Boolean] :required (false) if this column is required to
      #   appear in the file
      # @option opts [Boolean] :unique (false) if values in this column are
      #   expected to be unique among all rows in the file. This is only
      #   checked if the +check_unique+ setting is enabled.
      # @yield (see #parser)
      # @yieldparam (see #parser)
      def initialize(name, **opts, &parser)
        @name = name
        @options = { required: false, unique: false }.merge(opts)
        @parser = parser || IDENTITY_PARSER
      end

      # Get, or replace, the parser used to convert this column's raw values.
      #
      # The parser is +instance_exec+ed in the context of a
      # {FileRow::ParserContext}, so it can refer to the (parsed) values of
      # other columns in the same row by calling them as methods.
      #
      # @example
      #   col(:fare) { |value| currency == 'USD' ? value.to_f : value }
      #
      # @yieldparam value [String, nil] the column's raw value in a row
      # @yieldreturn [Object] the parsed value
      # @return [Proc] the parser
      def parser(&block)
        @parser = block if block
        @parser
      end

      # @return [Boolean] if this column is required to appear in the file
      def required?
        options[:required] ? true : false
      end

      # @note This is only checked if the +check_unique+ setting is enabled.
      #   See {UniqueValueCheck}.
      # @return [Boolean] if values in this column are expected to be unique
      #   among all rows in the file
      def unique?
        options[:unique] ? true : false
      end

      # @return [Boolean] if this column has a parser other than the default
      def parser?
        parser != IDENTITY_PARSER
      end

      # @return [String] a description of this column, like
      #   +"[stop_id: required, unique]"+
      def to_s
        flags = options.filter_map do |key, value|
          case value
          when true then key
          when false, nil then nil
          else "#{key}=#{value}"
          end
        end
        flags << 'has_parser' if parser?

        flags.empty? ? "[#{name}]" : "[#{name}: #{flags.join(', ')}]"
      end
    end
  end
end
