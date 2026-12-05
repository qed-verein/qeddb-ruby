source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

# Ruby interpreter version
ruby '>= 4.0.0'

# MYSQL database adapter
gem 'mysql2'

## PaperTrail for Version managment
gem 'paper_trail', '~> 15.2.0'
# Pundit for Authorization
gem 'pundit', '~> 2.5.2'
# Pundit Implications to handle permission implications
gem 'pundit_implications', '~> 0.1.1'
# Sorcery for Authentification
gem 'sorcery', '~> 0.18.0'
# awesome_print for Object Rendering
gem 'awesome_print', '~> 1.9.2'
# pagy for Paging
gem 'pagy', '~> 43.8.9'
# scenic for migrating views
gem 'scenic', '~> 1.9.0'
gem 'scenic-mysql_adapter'
# loaf for breadcrumbs
gem 'loaf', '~> 0.10.0'
# icons for buttons
gem 'material_icons', '~> 4.0.0'
# JQuery
gem 'jquery-rails', '~> 4.6.1'

# Bundle edge Rails instead: gem 'rails', github: 'rails/rails'
gem 'rails', '~> 7.1.0'
# Use Puma as the app server
gem 'puma', '~> 8.1'
# Build JSON APIs with ease. Read more: https://github.com/rails/jbuilder
gem 'jbuilder', '~> 2.15'
gem 'csv', "~> 3.3"

# Internationalization
gem 'rails-i18n'

# Reduces boot times through caching; required in config/boot.rb
gem 'bootsnap', '>= 1.26.2', require: false

gem 'sprockets-rails', require: 'sprockets/railtie'

# Typst for pdf generation
gem 'typst', '~> 0.15'

group :development, :test do
  # Call 'byebug' anywhere in the code to stop execution and get a debugger console
  gem 'byebug', '~> 13.0', platforms: %i[mri windows]
end

group :development do
  gem 'erb_lint', require: false
  # Access an interactive console on exception pages or by calling 'console' anywhere in the code.
  gem 'irb', require: false
  gem 'listen', '~> 3.10'
  gem 'rdoc', require: false
  gem 'rubocop', '~> 1.80', require: false
  gem 'rubocop-capybara', '~> 2.22', require: false
  gem 'rubocop-discourse', '~> 3.12', require: false
  gem 'rubocop-rails', '~> 2.33', require: false
  gem 'web-console', '>= 4.2.0'

  # Spring speeds up development by keeping your application running in the background. Read more: https://github.com/rails/spring
  gem 'spring'
  gem 'spring-watcher-listen', '~> 2.1'
end

group :test do
  # Adds support for Capybara system testing and selenium driver
  gem 'capybara', '>= 3.40'
  gem 'drb', '~> 2.2'
  gem 'minitest', '~> 6.1'
  gem 'selenium-webdriver', '~> 4.54'
end

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem 'tzinfo-data', platforms: %i[windows jruby]

gem 'sepa_king', '~> 0.14.0'
