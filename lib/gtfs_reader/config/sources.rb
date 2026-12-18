# frozen_string_literal: true

require_relative 'source'

module GtfsReader
  module Config
    # The collection of {Source sources} to read. Each method call defines (or
    # returns) the source of the same name.
    #
    # This is a +BasicObject+, so almost any name can be used for a source,
    # except for {#each} and {#[]}, and the few methods of +BasicObject+.
    #
    # @example
    #   GtfsReader.config do
    #     sources do
    #       halifax do
    #         url 'https://example.com/halifax.zip'
    #       end
    #     end
    #   end
    #
    #   GtfsReader.config.sources[:halifax] # => #<GtfsReader::Config::Source>
    class Sources < ::BasicObject
      def initialize
        @sources = {}
      end

      # @overload each(&block)
      #   @yieldparam name [Symbol] the name of a source
      #   @yieldparam source [Source] the source
      #   @return [Hash{Symbol => Source}]
      # @overload each
      #   @return [Enumerator]
      def each(&)
        @sources.each(&)
      end

      # @return [Array<Symbol>] the names of the sources, in the order they
      #   were defined
      def names
        @sources.keys
      end

      # @param name [Symbol] the name of a source
      # @return [Source, nil] the source with the given name
      def [](name)
        @sources[name]
      end

      # Defines a source, or returns the existing source, named after the
      # called method.
      #
      # @yield a block +instance_exec+ed on the {Source}
      # @yieldparam source [Source] the source
      # @return [Source] the source
      def method_missing(name, *_args, &)
        (@sources[name] ||= Source.new(name)).tap do |source|
          source.instance_exec(source, &) if ::Kernel.block_given?
        end
      end

      # @return [true] any method name may be used to define a source
      def respond_to_missing?(_name, _include_private = false)
        true
      end
    end
  end
end
