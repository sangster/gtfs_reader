# frozen_string_literal: true

module GtfsReader
  module Config
    # Defines a single column in a {FileDefinition file}.
    class Column
      # A "parser" which simply returns its input. Used by default.
      IDENTITY_PARSER = ->(value, _row) { value }

      # How +Symbol#to_proc+ procs (like +&:to_i+) describe their parameters.
      SYMBOL_PROC_PARAMETERS = [[:req], [:rest]].freeze

      # @return [Symbol] the name of the column, as it appears in the file's
      #   header row
      attr_reader :name

      # @return [Hash] the options this column was defined with
      attr_reader :options

      # @return [Proc] the parser, which takes a raw value and its row
      attr_reader :parser

      # @param name [Symbol] the name of the column
      # @param opts [Hash] options describing the column. Options other than
      #   those listed are kept, and visible in {Column#options} and
      #   {Column#to_s}.
      # @option opts [Boolean] :required (false) if this column is required to
      #   appear in the file
      # @option opts [Boolean] :unique (false) if values in this column are
      #   expected to be unique among all rows in the file. This is only
      #   checked if the +check_unique+ setting is enabled.
      # @yieldparam value [String, nil] the column's raw value in a row
      # @yieldparam row [FileRow] the row
      # @yieldreturn [Object] the parsed value
      def initialize(name, **opts, &parser)
        @name = name
        @options = { required: false, unique: false }.merge(opts)
        self.parser = parser || IDENTITY_PARSER
      end

      # Replace the parser used to convert this column's raw values.
      #
      # The parser is given the raw value and its {FileRow}, so it can refer
      # to the (parsed) values of other columns in the same row. A lambda
      # which takes only one argument, like +&:to_sym+ or one of {Types}, is
      # given only the value.
      #
      # @example
      #   file.col(:fare) { |value, row| row[:currency] == 'USD' ? value.to_f : value }
      #
      # @param parser [Proc] the new parser
      def parser=(parser)
        @parser = one_argument?(parser) ? ->(value, _row) { parser.call(value) } : parser
      end

      # @param value [String, nil] a raw value of this column
      # @param row [FileRow] the row containing the value
      # @return [Object] the parsed value
      def parse(value, row)
        parser.call(value, row)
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

      # Freeze this column and its options.
      # @return [self]
      def freeze
        options.freeze
        super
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

      private

      # Copy the options too, so the copy can be changed independently.
      def initialize_copy(source)
        super
        @options = source.options.dup
      end

      # Lambdas which take exactly one argument are given only the value. So
      # are +Symbol#to_proc+ procs, which would otherwise pass the row on as
      # an argument to the method. Other procs ignore arguments they don't
      # take.
      def one_argument?(parser)
        parser.lambda? && (parser.arity == 1 || parser.parameters == SYMBOL_PROC_PARAMETERS)
      end
    end
  end
end
