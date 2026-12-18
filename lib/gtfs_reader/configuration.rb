# frozen_string_literal: true

module GtfsReader
  # A collection of settings whose accessors are defined at runtime.
  #
  # The global configuration, returned by {GtfsReader.config}, defines these
  # settings:
  #
  # - +verbose+ [Boolean] log progress while updating sources (default: off)
  # - +skip_parsing+ [Boolean] give handlers each column's raw +String+ value,
  #   skipping the column parsers in the feed definition (default: off)
  # - +return_hashes+ [Boolean] give handlers each row as a +Hash+ of column
  #   names to values, rather than as an +Array+ of values (default: off)
  # - +check_unique+ [false, :warn, :raise] check that values in columns
  #   marked {Config::Column#unique? unique} are not repeated, before any rows
  #   are given to handlers. +:warn+ logs each duplicate; +:raise+ raises
  #   {DuplicateValueError}. This costs an extra read of the files with unique
  #   columns, and memory for every value in those columns. (default: off)
  # - +sources+ [Config::Sources] the GTFS feeds to read
  # - +feed_definition+ [Config::FeedDefinition] a feed definition. Note that
  #   each {Config::Source} has its own {Config::Source#feed_definition}, which
  #   is the one used to read it.
  #
  # @example
  #   GtfsReader.config do
  #     verbose true          # set a parameter
  #     verbose               # => true
  #     sources { ... }       # configure a block parameter
  #   end
  class Configuration
    # Creates simple configuration parameters which may be set by the user.
    #
    # Each parameter becomes a method which sets the parameter's value when
    # called with an argument, and returns it when called without one.
    #
    # @param names [Array<Symbol>] the names of the parameters to create
    # @return [void]
    def parameter(*names)
      names.each do |name|
        ivar = :"@#{name}"
        define_singleton_method(name) do |*values|
          raise ArgumentError, "#{name} takes at most one argument" if values.size > 1

          values.empty? ? instance_variable_get(ivar) : instance_variable_set(ivar, values.first)
        end
      end
    end

    # Creates a configuration parameter whose value is an object, configured by
    # passing a block to the parameter's method.
    #
    # The object is created lazily, the first time the method is called. Every
    # call returns the same object, and any block given is +instance_exec+ed on
    # it, with the object as the block's first argument.
    #
    # @param name [Symbol] the name of the parameter to create
    # @param obj_class [Class] the class of the parameter's value
    # @param init_args [Array] arguments for +obj_class.new+
    # @return [void]
    def block_parameter(name, obj_class, *init_args)
      obj = nil
      define_singleton_method(name) do |*args, &block|
        obj ||= obj_class.new(*init_args)
        obj.instance_exec(obj, *args, &block) if block
        obj
      end
    end
  end
end
