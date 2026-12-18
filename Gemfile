# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

group :development, :test do
  gem 'debug', '~> 1.9'
  gem 'irb', '~> 1.14'
  gem 'rake', '~> 13.2'
end

group :development do
  gem 'org-ruby', '~> 0.9', require: false # Renders README.org in YARD
  gem 'rubocop', '~> 1.72', require: false
  gem 'rubocop-rake', '~> 0.7', require: false
  gem 'rubocop-rspec', '~> 3.5', require: false
  gem 'yard', '~> 0.9', require: false
end

group :test do
  gem 'rspec', '~> 3.13'
  gem 'simplecov', require: false
  gem 'webmock', '~> 3.24'
end
