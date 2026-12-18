# frozen_string_literal: true

require 'logger'

module GtfsReader
  # The logger used by GtfsReader to report its progress.
  #
  # By default, messages at +INFO+ and above are written to +$stderr+. Supply
  # your own logger (e.g. +Rails.logger+) with {Log.logger=}.
  #
  # @example Log to a file
  #   GtfsReader::Log.logger = Logger.new('gtfs.log')
  #   GtfsReader::Log.colorize = false
  module Log
    # ANSI SGR codes for the colours used in log messages.
    COLORS = {
      red: 31,
      green: 32,
      yellow: 33,
      magenta: 35,
      cyan: 36,
      light_yellow: 93
    }.freeze

    # Maps level names to their {::Logger} severity.
    LEVELS = {
      debug: ::Logger::DEBUG,
      info: ::Logger::INFO,
      warn: ::Logger::WARN,
      error: ::Logger::ERROR,
      fatal: ::Logger::FATAL
    }.freeze

    class << self
      # @!method debug(message = nil, &block)
      #   Log a message at the +DEBUG+ level.
      #   @param message [String, nil] the message
      #   @yieldreturn [String] the message. The block is only called if the
      #     message will be logged, so it can do expensive formatting.
      #   @return [nil]
      # @!method info(message = nil, &block)
      #   Log a message at the +INFO+ level.
      #   @param message [String, nil] the message
      #   @yieldreturn [String] the message. The block is only called if the
      #     message will be logged, so it can do expensive formatting.
      #   @return [nil]
      # @!method warn(message = nil, &block)
      #   Log a message at the +WARN+ level.
      #   @param message [String, nil] the message
      #   @yieldreturn [String] the message. The block is only called if the
      #     message will be logged, so it can do expensive formatting.
      #   @return [nil]
      # @!method error(message = nil, &block)
      #   Log a message at the +ERROR+ level.
      #   @param message [String, nil] the message
      #   @yieldreturn [String] the message. The block is only called if the
      #     message will be logged, so it can do expensive formatting.
      #   @return [nil]
      # @!method fatal(message = nil, &block)
      #   Log a message at the +FATAL+ level.
      #   @param message [String, nil] the message
      #   @yieldreturn [String] the message. The block is only called if the
      #     message will be logged, so it can do expensive formatting.
      #   @return [nil]
      LEVELS.each_key do |level|
        define_method(level) { |*args, &block| log(level, *args, &block) }
      end

      # Log a message at the given level.
      #
      # @param level [Symbol] one of the keys of {LEVELS}
      # @param args [Array] passed to the logger's method for +level+
      # @return [nil]
      def log(level, *args, &)
        logger.public_send(level, *args, &) unless quiet? && LEVELS.fetch(level) < ::Logger::WARN
        nil
      end

      # @overload logger
      #   @return [::Logger] the current logger, creating the default if needed
      # @overload logger(&block)
      #   @deprecated Use {logger=} instead.
      #   @yieldreturn [::Logger] the logger to use from now on
      #   @return [::Logger]
      def logger
        @logger = yield if block_given?
        @logger ||= default_logger
      end

      # @!attribute [w] logger
      #   @param value [::Logger, nil] the logger to use from now on, or +nil+
      #     to restore the default
      attr_writer :logger

      # @param level [Symbol] one of the keys of {LEVELS}
      # @raise [ArgumentError] if +level+ is unknown
      def level=(level)
        logger.level = LEVELS.fetch(level) do
          raise ArgumentError, "unknown log level #{level.inspect}"
        end
      end

      # @return [Integer] the {::Logger} severity of the current logger
      def level
        logger.level
      end

      # Discard messages below +WARN+ level for the duration of the given
      # block, so only warnings and errors are logged.
      #
      # @yield the block to run quietly
      # @return [Object] the block's return value
      def quiet
        was_quiet = @quiet
        @quiet = true
        yield
      ensure
        @quiet = was_quiet
      end

      # @return [Boolean] if the logger is within a {quiet} block
      def quiet?
        @quiet ? true : false
      end

      # @param value [Boolean] whether to wrap log messages in ANSI colour
      #   codes. Defaults to +true+ when +$stderr+ is a terminal.
      attr_writer :colorize

      # @return [Boolean] whether log messages include ANSI colour codes
      def colorize?
        @colorize = $stderr.tty? if @colorize.nil?
        @colorize
      end

      # @param text [#to_s]
      # @param color [Symbol] one of the keys of {COLORS}
      # @return [String] +text+ in the given colour, if {colorize?}
      def color(text, color)
        sgr(text, COLORS.fetch(color))
      end

      # @param text [#to_s]
      # @return [String] +text+, underlined if {colorize?}
      def underline(text)
        sgr(text, 4)
      end

      private

      def sgr(text, code)
        colorize? ? "\e[#{code}m#{text}\e[0m" : text.to_s
      end

      def default_logger
        ::Logger.new($stderr, level: ::Logger::INFO, progname: 'gtfs_reader')
      end
    end
  end
end
