# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rspec/core/rake_task'
require 'rubocop/rake_task'
require 'yard'

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new(:rubocop)

YARD::Rake::YardocTask.new(:yard) do |t|
  t.stats_options = ['--list-undoc']
end

desc 'Open an IRB console with gtfs_reader loaded'
task :console do
  exec 'irb', '-I', 'lib', '-r', 'gtfs_reader'
end

task default: %i[spec rubocop]
