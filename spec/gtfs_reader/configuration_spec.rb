# frozen_string_literal: true

RSpec.describe GtfsReader::Configuration do
  subject(:config) { described_class.new }

  describe '#parameter' do
    before { config.parameter :color, :size }

    it { expect(config.color).to be_nil }
    it { expect { config.color 'red' }.to change(config, :color).from(nil).to('red') }

    it 'returns the new value when set' do
      expect(config.size(3)).to eq 3
    end

    it 'can be set to false' do
      config.color true
      expect { config.color false }.to change(config, :color).from(true).to(false)
    end

    it 'can be set to nil' do
      config.color true
      expect { config.color nil }.to change(config, :color).to(nil)
    end

    it { expect { config.color 1, 2 }.to raise_error ArgumentError }

    it 'is set on this instance only' do
      expect(described_class.new).not_to respond_to(:color)
    end
  end

  describe '#block_parameter' do
    before { config.block_parameter :section, Struct.new(:value, :extra), 'initial' }

    it 'creates the object lazily, with the given arguments' do
      expect(config.section.value).to eq 'initial'
    end

    it 'returns the same object every time' do
      section = config.section
      expect(config.section).to be section
    end

    it 'evaluates the block on the object' do
      config.section { self.value = 'changed' }
      expect(config.section.value).to eq 'changed'
    end

    it 'yields the object and any arguments to the block' do
      config.section(:arg) { |obj, arg| obj.extra = arg }
      expect(config.section.extra).to eq :arg
    end
  end
end
