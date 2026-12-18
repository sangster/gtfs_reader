# frozen_string_literal: true

RSpec.describe GtfsReader::GtfsError do
  [
    GtfsReader::HttpError, GtfsReader::UnknownSourceError, GtfsReader::SkipSourceError,
    GtfsReader::HandlerMissingError, GtfsReader::ParserRecursionError, GtfsReader::FileReaderError,
    GtfsReader::RequiredColumnsMissing, GtfsReader::RequiredFilenamesMissing,
    GtfsReader::Config::SourceDefinitionError, GtfsReader::Config::FileDefinitionError
  ].each do |error|
    it("is the superclass of #{error}") { expect(error).to be < described_class }
  end

  it { expect(described_class).to be < StandardError }

  describe GtfsReader::RequiredColumnsMissing do
    subject(:error) { described_class.new(%i[a b]) }

    it { is_expected.to have_attributes(columns: %i[a b], message: 'Required columns missing: a, b') }
  end

  describe GtfsReader::RequiredFilenamesMissing do
    subject(:error) { described_class.new(%w[a.txt b.txt]) }

    it { is_expected.to have_attributes(filenames: %w[a.txt b.txt], message: /missing from zip file: a.txt, b.txt/) }
  end
end
