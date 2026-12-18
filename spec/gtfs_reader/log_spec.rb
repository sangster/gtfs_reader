# frozen_string_literal: true

RSpec.describe GtfsReader::Log do
  subject(:log) { described_class }

  describe 'logging methods' do
    %i[debug info warn error fatal].each do |level|
      it "##{level} logs a message at #{level} level" do
        log.public_send(level, "a #{level} message")
        expect(log_output.string).to match(/#{level.upcase}.*a #{level} message/)
      end

      it "##{level} accepts a block" do
        log.public_send(level) { 'from a block' }
        expect(log_output.string).to include('from a block')
      end

      it "##{level} returns nil" do
        expect(log.public_send(level, 'x')).to be_nil
      end
    end

    it 'does not evaluate blocks below the log level' do
      log.level = :warn
      expect { |b| log.info(&b) }.not_to yield_control
    end
  end

  describe '.logger' do
    it 'creates a default logger' do
      log.logger = nil
      expect(log.logger).to be_a(Logger).and have_attributes(level: Logger::INFO)
    end

    it 'can be replaced with a block' do
      other = Logger.new(nil)
      log.logger { other }
      expect(log.logger).to be other
    end

    it 'can be replaced with logger=' do
      other = Logger.new(nil)
      log.logger = other
      expect(log.logger).to be other
    end
  end

  describe '.level=' do
    {
      debug: Logger::DEBUG, info: Logger::INFO, warn: Logger::WARN, error: Logger::ERROR, fatal: Logger::FATAL
    }.each do |name, value|
      it "sets the level to #{name}" do
        log.level = name
        expect(log.level).to eq value
      end
    end

    it { expect { log.level = :snake }.to raise_error ArgumentError, /snake/ }
  end

  describe '.quiet' do
    it 'discards messages below WARN within the block' do
      log.quiet do
        log.debug('hidden')
        log.info('hidden')
      end
      expect(log_output.string).to be_empty
    end

    it 'keeps warnings and errors within the block' do
      log.quiet do
        log.warn('a warning')
        log.error('an error')
      end
      expect(log_output.string).to include('a warning', 'an error')
    end

    it 'is quiet? only within the block' do
      expect([log.quiet { log.quiet? }, log.quiet?]).to eq [true, false]
    end

    it 'stays quiet after a nested block' do
      log.quiet do
        log.quiet { nil }
        log.info('hidden')
      end
      expect(log_output.string).to be_empty
    end

    it 'logs everything again afterwards' do
      log.quiet { nil }
      log.info('shown')
      expect(log_output.string).to include('shown')
    end

    it 'logs everything again after an error' do
      expect { log.quiet { raise 'boom' } }.to raise_error('boom')
      log.info('shown')
      expect(log_output.string).to include('shown')
    end

    it "returns the block's value" do
      expect(log.quiet { 42 }).to eq 42
    end
  end

  describe 'colours' do
    it 'are omitted when colorize is off' do
      log.colorize = false
      expect([log.color('x', :red), log.underline('y')]).to eq %w[x y]
    end

    it 'use ANSI codes when colorize is on' do
      log.colorize = true
      expect([log.color('x', :red), log.underline('y')]).to eq ["\e[31mx\e[0m", "\e[4my\e[0m"]
    end

    it 'default to whether $stderr is a terminal' do
      log.colorize = nil
      allow($stderr).to receive(:tty?).and_return(true)
      expect(log).to be_colorize
    end

    it { expect { log.color('x', :plaid) }.to raise_error KeyError }
  end
end
