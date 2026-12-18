# frozen_string_literal: true

require_relative 'lib/gtfs_reader/version'

Gem::Specification.new do |spec|
  spec.name = 'gtfs_reader'
  spec.version = GtfsReader::VERSION
  spec.authors = ['Jon Sangster']
  spec.email = ['jon@ertt.ca']

  spec.summary = 'Read General Transit Feed Specification (GTFS) zip files'
  spec.description = <<~DESC.tr("\n", ' ').strip
    Reads and parses zip files conforming to the General Transit Feed
    Specification (GTFS). Such files can take up quite a bit of memory when
    inflated, so this gem reads them as a stream of rows, passing each row (or
    batch of rows) to handlers you define.
  DESC
  spec.homepage = 'https://github.com/sangster/gtfs_reader'
  spec.license = 'GPL-2.0-or-later'
  spec.required_ruby_version = '>= 3.3'

  spec.metadata = {
    'homepage_uri' => spec.homepage,
    'changelog_uri' => "#{spec.homepage}/blob/master/CHANGELOG.org",
    'bug_tracker_uri' => "#{spec.homepage}/issues",
    'documentation_uri' => "https://rubydoc.info/gems/gtfs_reader/#{spec.version}",
    'rubygems_mfa_required' => 'true'
  }

  spec.files = Dir['lib/**/*.rb', 'CHANGELOG.org', 'LICENSE', 'README.org']
  spec.require_paths = ['lib']
  spec.extra_rdoc_files = %w[README.org CHANGELOG.org LICENSE]

  # Both were default gems before Ruby 3.4/4.0 made them bundled gems, so they
  # must now be declared explicitly.
  spec.add_dependency 'bigdecimal', '>= 3.1'
  spec.add_dependency 'csv', '~> 3.2'
  spec.add_dependency 'logger', '~> 1.5'
  spec.add_dependency 'rubyzip', '>= 2.3', '< 4'
end
