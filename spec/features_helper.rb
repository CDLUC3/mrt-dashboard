# frozen_string_literal: true

require 'rails_helper'
require 'capybara/dsl'
require 'capybara/rails'
require 'capybara/rspec'
require 'support/downloads'
require 'webmock/rspec'

RSpec.configure do |config|
  config.before(:each) do
    # WebMock.disable_net_connect!(allow_localhost: true)
    WebMock.allow_net_connect!(net_http_connect_on_start: true)
  end
  config.after(:each) do
    Downloads.clear!
  end
  config.after(:all) do
    Downloads.remove_directory!
  end
end

# Suppress session reset errors from ChromeDriver CDP protocol
# See: https://github.com/teamcapybara/capybara/issues/2810
# Patches Capybara::Session to handle invalid URL errors during reset
module CapybaraSessionResetPatch
  def reset!
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError => e
    # Ignore "* is not a valid URL" errors during session cleanup
    raise unless e.message.include?('is not a valid URL')
  end
end

Capybara::Session.prepend(CapybaraSessionResetPatch)

# ------------------------------------------------------------
# Capybara etc.

Capybara.default_driver = :rack_test

# This is a customisation of the default :selenium_chrome_headless config in:
# https://github.com/teamcapybara/capybara/blob/master/lib/capybara.rb
#
# This adds the --no-sandbox flag to fix TravisCI as described here:
# https://docs.travis-ci.com/user/chrome#sandboxing
Capybara.javascript_driver = :selenium_chrome_headless

RSpec.configure do |config|

  config.before(:each, type: :feature, js: false) do
    Capybara.use_default_driver
    Capybara.default_max_wait_time = 5
  end

  config.before(:each, type: :feature, js: true) do
    # Webdrivers.cache_time = 0
    Capybara.current_driver = :selenium_chrome_headless
    # Toggle the following when needed during testing
    # Capybara.current_driver = :selenium_chrome
    Capybara.default_max_wait_time = 5
  end

end

Capybara.configure do |config|
  config.default_max_wait_time = 5 # seconds
  config.server                = :webrick
  config.raise_server_errors   = true
end

# ------------------------------------------------------------
# Capybara helpers

def wait_for_ajax!
  Timeout.timeout(Capybara.default_max_wait_time) do
    loop until page.evaluate_script("(typeof Ajax === 'undefined') ? 0 : Ajax.activeRequestCount").zero?
  end
end

def log_in_with(user_id, password)
  visit login_path

  within 'div.pwlogin' do
    fill_in 'login', with: user_id
    fill_in 'password', with: password
    click_button 'Login'
  end
  wait_for_ajax!
end

def log_out!
  # faster than unless page.has_content?, see https://blog.codeship.com/faster-rails-tests/
  # return if page.has_no_content?('Logout')
  return unless page.text.include?('Logout')

  within 'nav.menu' do
    find('span.login-message').click
    click_link('Logout', match: :first)
  end
end
