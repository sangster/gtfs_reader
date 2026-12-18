# frozen_string_literal: true

require 'tmpdir'
require 'zip'

# Helpers for building GTFS fixtures.
module GtfsHelpers
  FIXTURES = File.expand_path('../fixtures', __dir__)

  # @return [StringIO] everything written to GtfsReader::Log in this example
  def log_output
    @log_output ||= StringIO.new
  end

  # @return [String] the path to a file in spec/fixtures
  def fixture_path(*parts)
    File.join(FIXTURES, *parts)
  end

  # @return [Hash{String => String}] the files of a fixture directory, by name
  def fixture_files(dir)
    Dir[fixture_path(dir, '*.txt')].to_h { |path| [File.basename(path), File.read(path)] }
  end

  # @return [String] a temporary directory, removed after the example
  def spec_tmpdir
    @spec_tmpdir ||= Dir.mktmpdir('gtfs_reader_spec')
  end

  # Build a zip file in a temporary directory.
  #
  # @param files [Hash{String => String}] the contents of each entry, by name
  # @param name [String] the zip's filename
  # @return [String] the zip's path
  def build_zip(files, name: 'feed.zip')
    path = File.join(spec_tmpdir, name)
    Zip::OutputStream.open(path) do |zip|
      files.each do |entry_name, contents|
        zip.put_next_entry(entry_name)
        zip.write(contents)
      end
    end
    path
  end

  # @return [String] a zip of the sample feed in spec/fixtures/sample-feed
  def sample_feed_zip
    build_zip(fixture_files('sample-feed'), name: 'sample-feed.zip')
  end
end
