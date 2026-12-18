# frozen_string_literal: true

RSpec.describe GtfsReader::GtfsError do
  [
    GtfsReader::HttpError, GtfsReader::UnknownSourceError, GtfsReader::SkipSourceError,
    GtfsReader::ParserRecursionError, GtfsReader::FileReaderError, GtfsReader::MissingFileError,
    GtfsReader::InvalidValueError,
    GtfsReader::RequiredColumnsMissing, GtfsReader::RequiredFilenamesMissing, GtfsReader::DuplicateValueError,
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

  describe GtfsReader::DuplicateValueError do
    subject(:error) do
      described_class.new(filename: 'stops.txt', column: :stop_id, value: 'S1', line: 9, first_line: 3)
    end

    it { is_expected.to have_attributes(filename: 'stops.txt', column: :stop_id, value: 'S1', line: 9, first_line: 3) }
    it { expect(error.message).to eq 'stops.txt: duplicate stop_id "S1" on line 9 (first seen on line 3)' }
  end

  describe GtfsReader::InvalidValueError do
    subject(:error) { described_class.new('"x" is not a number') }

    it { is_expected.to have_attributes(reason: '"x" is not a number', message: '"x" is not a number') }
    it { is_expected.not_to be_located }

    context 'when located' do
      subject(:located) { error.locate(filename: 'stops.txt', column: :stop_lat, line: 4) }

      it { is_expected.to be_located }
      it { is_expected.to have_attributes(filename: 'stops.txt', column: :stop_lat, line: 4) }
      it { expect(located.message).to eq 'stops.txt: invalid stop_lat on line 4: "x" is not a number' }
    end
  end
end
