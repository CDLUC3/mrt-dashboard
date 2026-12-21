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

# Override https://github.com/teamcapybara/capybara/blob/master/lib/capybara/selenium/driver_specializations/chrome_driver.rb
module ChromeDriverResetPatch
  def reset!
    # Use instance variable directly so we avoid starting the browser just to reset the session
    return unless @browser

    switch_to_window(window_handles.first)
    window_handles.slice(1..).each { |win| close_window(win) }
    return super if chromedriver_version < 73

    timer = Capybara::Helpers.timer(expire_in: 10)
    begin
      clear_storage unless uniform_storage_clear?
      @browser.navigate.to('about:blank')
      wait_for_empty_page(timer)
    rescue *unhandled_alert_errors
      accept_unhandled_reset_alert
      retry
    end

    execute_cdp('Storage.clearDataForOrigin', origin: 'http://127.0.0.1', storageTypes: storage_types_to_clear)
  end
end

require 'capybara/selenium/driver_specializations/chrome_driver'
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeDriverResetPatch)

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
  find('nav.menu span.login-message, main p.error-message', text: /Logged in as |Login unsuccessful/)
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
