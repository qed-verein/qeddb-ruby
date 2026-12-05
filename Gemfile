source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

# Ruby interpreter version
ruby '>= 4.0.0'

# Keep Bundler aligned with Ruby 4.0's default JSON gem.
gem 'json', '~> 2.18.3'

# Workaround for https://github.com/ffi/ffi/issues/1105
gem 'ffi', '~> 1.16.3'

# MYSQL database adapter
gem 'mysql2'

## PaperTrail for Version managment
gem 'paper_trail', '~> 15.2.0'
# Pundit for Authorization
gem 'pundit', '~> 2.5.0'
# Pundit Implications to handle permission implications
gem 'pundit_implications', '~> 0.1.0'
# Sorcery for Authentification
gem 'sorcery', '~> 0.17.0'
# awesome_print for Object Rendering
gem 'awesome_print', '~> 1.9.0'
# pagy for Paging
gem 'pagy', '~> 3.8.3'
# scenic for migrating views
gem 'scenic', '~> 1.9.0'
gem 'scenic-mysql_adapter'
# loaf for breadcrumbs
gem 'loaf', '~> 0.10.0'
# icons for buttons
gem 'material_icons', '~> 4.0.0'
# JQuery
gem 'jquery-rails', '~> 4.6.0'

# Bundle edge Rails instead: gem 'rails', github: 'rails/rails'
gem 'rails', '~> 6.1.4'
# Use Puma as the app server
gem 'puma', '~> 5.0'
# Build JSON APIs with ease. Read more: https://github.com/rails/jbuilder
gem 'jbuilder', '~> 2.7'

# Internationalization
gem 'rails-i18n'

# Use Redis adapter to run Action Cable in production
# gem 'redis', '~> 4.0'
# Use Active Model has_secure_password
# gem 'bcrypt', '~> 3.1.7'

# Use Capistrano for deployment
# gem 'capistrano-rails', group: :development
# Use Active Storage variant
# gem 'image_processing', '~> 1.2'

# Reduces boot times through caching; required in config/boot.rb
gem 'bootsnap', '>= 1.4.2', require: false

gem 'sprockets-rails', require: 'sprockets/railtie'

# Typst for pdf generation
gem 'typst', '~> 0.15'

group :development, :test do
  # Call 'byebug' anywhere in the code to stop execution and get a debugger console
  # Downgrade to version 12 for compatiblity to Ruby 3.1
  gem 'byebug', '~> 12.0', platforms: %i[mri windows]
end

group :development do
  gem 'erb_lint', require: false
  # Access an interactive console on exception pages or by calling 'console' anywhere in the code.
  gem 'irb', require: false
  gem 'listen', '~> 3.3'
  gem 'rdoc', require: false
  gem 'rubocop', '~> 1.80', require: false
  gem 'rubocop-capybara', '~> 2.22', require: false
  gem 'rubocop-discourse', '~> 3.12', require: false
  gem 'rubocop-rails', '~> 2.33', require: false
  gem 'web-console', '>= 4.1.0'
  # Spring speeds up development by keeping your application running in the background. Read more: https://github.com/rails/spring
  gem 'spring'
  gem 'spring-watcher-listen', '~> 2.0.0'
end

group :test do
  # Adds support for Capybara system testing and selenium driver
  gem 'capybara', '>= 3.26'
  gem 'drb', '~> 2.2'
  # Explicitly set version, since Rails 6.1 doesn't support newer versions
  gem 'minitest', '<5.19'
  gem 'selenium-webdriver', '~> 4.35.0'
end

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem 'tzinfo-data', platforms: %i[windows jruby]

gem 'sepa_king', '~> 0.14.0'

# Workaround: https://stackoverflow.com/questions/79360526/uninitialized-constant-activesupportloggerthreadsafelevellogger-nameerror
gem 'concurrent-ruby', '1.3.4'
# Downgrade mail due to some ugly 'argument error' bugs when sending emails
gem 'mail', '~> 2.8.1'

# Required because mutex_m is not longer a standard Gem in Ruby 3.4
gem 'mutex_m'

# Required because benchmark is no longer part of Ruby's default gems in Ruby 4.0.
gem 'benchmark'

# Required because csv is no longer part of Ruby's default gems.
gem 'csv'
