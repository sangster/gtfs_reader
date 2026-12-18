# frozen_string_literal: true

module GtfsReader
  # Passes each row of a file, one at a time, to the handler defined for that
  # file.
  #
  # Handlers are defined with a DSL, where calling a method defines the handler
  # for the file of the same name.
  #
  # @example
  #   FeedHandler.new do
  #     agency { |row| puts row[:agency_name] }
  #     stops  { |row| puts row[:stop_name] }
  #   end
  #
  # @see Config::Source#handlers
  class FeedHandler
    # @param args [Array] arguments passed to the block
    # @yield a block +instance_exec+ed on a {FeedHandlerDsl}
    def initialize(args = [], &)
      @read_callbacks = {}
      FeedHandlerDsl.new(self).instance_exec(*args, &)
    end

    # @param filename [Symbol] the name of a file, without its extension
    # @return [Boolean] if this handler can handle the given file
    def handler?(filename)
      @read_callbacks.key?(filename)
    end

    # Pass each of the rows to the handler defined for the given file.
    #
    # @param filename [Symbol] the name of the file, without its extension
    # @param rows [Enumerable] the file's rows
    # @return [void]
    def handle_file(filename, rows)
      callback = @read_callbacks[filename] or return

      rows.each(&callback)
      nil
    end

    # Define the handler for a file.
    #
    # @param filename [Symbol] the name of the file, without its extension
    # @yieldparam row [Hash, Array] a row from the file
    # @return [Proc] the handler
    def create_read_handler(filename, *_args, &block)
      @read_callbacks[filename] = block
    end
  end

  # The DSL used to define the handlers of a {FeedHandler}. Every method call
  # defines the handler for the file of the same name.
  class FeedHandlerDsl
    # @param feed_handler [FeedHandler] the handler to configure
    def initialize(feed_handler)
      @feed_handler = feed_handler
    end

    # Define the handler for the file named after the called method.
    #
    # @yieldparam row [Hash, Array] a row from the file
    # @return [Proc] the handler
    def method_missing(filename, *, &)
      @feed_handler.create_read_handler(filename, *, &)
    end

    # @return [true] any method name may be used to define a handler
    def respond_to_missing?(_name, _include_private = false)
      true
    end
  end
end
