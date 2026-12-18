# frozen_string_literal: true

module GtfsReader
  # Passes the rows of a file, in batches, to the handler defined for that file.
  # Useful for inserting rows into a database in bulk.
  #
  # Each file's handler is defined with a block containing up to three
  # callbacks:
  #
  # - +before+ (optional) is called once, before the file is read.
  # - +read+ (optional) is called with each row, and returns the value to
  #   add to the batch in its place.
  # - +bulk+ (required) is called with each batch of rows.
  #
  # @example
  #   BulkFeedHandler.new(500) do
  #     stops do
  #       before { puts 'Reading stops...' }
  #       read   { |row| row.merge(imported_at: Time.now) }
  #       bulk   { |rows, count, total, columns| Stop.insert_all(rows) }
  #     end
  #   end
  #
  # @see Config::Source#handlers
  class BulkFeedHandler
    # @return [Integer] the maximum number of rows in a batch
    attr_reader :bulk_size

    # @param bulk_size [Integer] the maximum number of rows in a batch
    # @param args [Array] arguments passed to the block
    # @yield a block +instance_exec+ed on a {BulkFeedHandlerDsl}
    # @raise [HandlerMissingError] if a file's handler has no +bulk+ callback
    def initialize(bulk_size, args = [], &)
      raise ArgumentError, "bulk size must be positive, not #{bulk_size}" unless bulk_size.positive?

      @bulk_size = bulk_size
      @callbacks = {}
      BulkFeedHandlerDsl.new(self).instance_exec(*args, &)
    end

    # @param filename [Symbol] the name of a file, without its extension
    # @return [Boolean] if this handler can handle the given file
    def handler?(filename)
      @callbacks.key?(filename)
    end

    # Pass the rows from the given file, in batches, to its +bulk+ callback.
    #
    # The +bulk+ callback receives four arguments:
    #
    # 1. +values+ [Array] the rows in this batch
    # 2. +count+ [Integer] the number of rows in this batch
    # 3. +total+ [Integer] the number of rows processed so far, including
    #    this batch
    # 4. +columns+ [Array<Symbol>] the names of the columns in each row
    #
    # @param filename [Symbol] the name of the file, without its extension
    # @param reader [FileReader] the file's rows
    # @return [nil]
    def handle_file(filename, reader)
      unless handler?(filename)
        Log.info { "No handler registered for #{Log.color(filename, :red)}.txt" }
        return
      end

      calls = @callbacks[filename]
      calls[:before]&.call

      rows = calls[:read] ? reader.lazy.map(&calls[:read]) : reader
      total = 0
      rows.each_slice(bulk_size) do |values|
        total += values.size
        calls[:bulk].call(values, values.size, total, reader.col_names)
      end
      nil
    end

    # Define a callback for a file.
    #
    # @param kind [Symbol] +:before+, +:read+, or +:bulk+
    # @param filename [Symbol] the name of the file, without its extension
    # @param block [Proc] the callback
    # @return [Proc] the callback
    def create_callback(kind, filename, block)
      Log.debug { "create callback (#{Log.color(kind.to_s.center(6), :magenta)}) #{Log.color(filename, :red)}" }
      (@callbacks[filename] ||= {})[kind] = block
    end

    # @param kind [Symbol] +:before+, +:read+, or +:bulk+
    # @param filename [Symbol] the name of a file, without its extension
    # @return [Boolean] if a callback of the given kind is defined for the file
    def callback?(kind, filename)
      @callbacks.fetch(filename, {}).key?(kind)
    end
  end

  # The DSL used to define the handlers of a {BulkFeedHandler}. Every method
  # call defines the handler for the file of the same name.
  class BulkFeedHandlerDsl
    # @param feed_handler [BulkFeedHandler] the handler to configure
    def initialize(feed_handler)
      @feed_handler = feed_handler
    end

    # Define the callbacks for the file named after the called method.
    #
    # @yield a block +instance_exec+ed on a {BulkDsl}
    # @raise [HandlerMissingError] if the block doesn't define a +bulk+
    #   callback
    # @return [void]
    def method_missing(filename, *_args, &)
      BulkDsl.new(@feed_handler, filename).instance_exec(&)
      return if @feed_handler.callback?(:bulk, filename)

      raise HandlerMissingError, "No bulk block for #{filename}"
    end

    # @return [true] any method name may be used to define a handler
    def respond_to_missing?(_name, _include_private = false)
      true
    end
  end

  # The DSL used to define the callbacks for a single file in a
  # {BulkFeedHandler}.
  class BulkDsl
    # @param feed_handler [BulkFeedHandler] the handler to configure
    # @param filename [Symbol] the name of the file, without its extension
    def initialize(feed_handler, filename)
      @feed_handler = feed_handler
      @filename = filename
    end

    # @yield called once, before the file is read
    # @return [Proc]
    def before(&block)
      @feed_handler.create_callback(:before, @filename, block)
    end

    # @yieldparam row [Hash, Array] a row from the file
    # @yieldreturn [Object] the value to add to the batch in place of +row+
    # @return [Proc]
    def read(&block)
      @feed_handler.create_callback(:read, @filename, block)
    end

    # @yieldparam values [Array] the rows in this batch
    # @yieldparam count [Integer] the number of rows in this batch
    # @yieldparam total [Integer] the number of rows processed so far
    # @yieldparam columns [Array<Symbol>] the names of the columns in each row
    # @return [Proc]
    def bulk(&block)
      @feed_handler.create_callback(:bulk, @filename, block)
    end
  end
end
