# frozen_string_literal: true

RSpec.describe GtfsReader::Config::FeedDefinition do
  subject(:feed) { described_class.new }

  it { is_expected.to have_attributes(files: [], required_files: [], optional_files: []) }

  describe '#file' do
    it 'returns nil for an undefined file' do
      expect(feed.file(:undefined)).to be_nil
    end

    it 'defines a file, evaluating the block on its definition' do
      feed.file(:agency, required: true) { col :agency_name, required: true }

      expect(feed.file(:agency)).to have_attributes(name: :agency, required?: true)
      expect(feed.file(:agency).column_names).to eq [:agency_name]
    end

    it 'returns the definition' do
      expect(feed.file(:agency) { nil }).to be_a GtfsReader::Config::FileDefinition
    end

    it 'adds to an existing definition' do
      feed.file(:agency) { col :agency_name }
      feed.file(:agency) { col :agency_url }

      expect(feed.file(:agency).column_names).to eq %i[agency_name agency_url]
    end
  end

  context 'with required and optional files' do
    before do
      feed.file(:agency, required: true) { nil }
      feed.file(:shapes) { nil }
      feed.file(:stops, required: true) { nil }
    end

    it { expect(feed.files.map(&:name)).to eq %i[agency shapes stops] }
    it { expect(feed.required_files.map(&:name)).to eq %i[agency stops] }
    it { expect(feed.optional_files.map(&:name)).to eq %i[shapes] }
  end
end
