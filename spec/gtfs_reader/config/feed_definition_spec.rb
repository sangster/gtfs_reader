# frozen_string_literal: true

RSpec.describe GtfsReader::Config::FeedDefinition do
  subject(:feed) { described_class.new }

  it { is_expected.to have_attributes(files: [], required_files: [], optional_files: []) }

  it 'yields itself to a block' do
    feed = described_class.new { |f| f.file :agency }
    expect(feed.files.map(&:name)).to eq [:agency]
  end

  describe '#[]' do
    it 'returns nil for an undefined file' do
      expect(feed[:undefined]).to be_nil
    end

    it 'returns a defined file' do
      feed.file :agency
      expect(feed[:agency]).to have_attributes(name: :agency)
    end
  end

  describe '#file' do
    it 'defines a file, yielding its definition' do
      feed.file(:agency, required: true) { |file| file.col :agency_name, required: true }

      expect(feed[:agency]).to have_attributes(name: :agency, required?: true)
      expect(feed[:agency].column_names).to eq [:agency_name]
    end

    it 'returns the definition' do
      expect(feed.file(:agency)).to be_a(GtfsReader::Config::FileDefinition).and be feed[:agency]
    end

    it 'adds to an existing definition' do
      feed.file(:agency) { |file| file.col :agency_name }
      feed.file(:agency) { |file| file.col :agency_url }

      expect(feed[:agency].column_names).to eq %i[agency_name agency_url]
    end
  end

  context 'with required and optional files' do
    before do
      feed.file(:agency, required: true)
      feed.file(:shapes)
      feed.file(:stops, required: true)
    end

    it { expect(feed.files.map(&:name)).to eq %i[agency shapes stops] }
    it { expect(feed.required_files.map(&:name)).to eq %i[agency stops] }
    it { expect(feed.optional_files.map(&:name)).to eq %i[shapes] }
  end

  describe '#freeze' do
    before { feed.file(:agency) { |file| file.col :agency_name } }

    it 'freezes its files and their columns' do
      feed.freeze
      expect([feed[:agency], feed[:agency][:agency_name]]).to all be_frozen
    end

    it 'prevents files from being added' do
      feed.freeze
      expect { feed.file :stops }.to raise_error FrozenError
    end
  end

  describe '#customize' do
    subject(:copy) { feed.customize { |f| f.file(:agency) { |file| file.col :agency_url } } }

    before { feed.file(:agency) { |file| file.col :agency_name } }

    it 'changes a copy' do
      expect(copy[:agency].column_names).to eq %i[agency_name agency_url]
    end

    it 'leaves the original unchanged' do
      copy
      expect(feed[:agency].column_names).to eq %i[agency_name]
    end

    it 'can extend a frozen definition' do
      feed.freeze
      expect(copy).not_to be_frozen
    end

    it 'returns a plain copy without a block' do
      expect(feed.customize.files.map(&:name)).to eq [:agency]
    end
  end
end
