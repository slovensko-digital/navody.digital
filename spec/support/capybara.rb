Capybara.register_driver :chrome do |app|
  options = Selenium::WebDriver::Chrome::Options.new(args: %w(headless disable-gpu disable-logging no-sandbox))
  # Keep the browser independent of external analytics, fonts and CAPTCHA scripts.
  options.add_argument('--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1, EXCLUDE localhost')
  options.add_preference(:download, default_directory: BrowserDownloads::DIRECTORY)
  Capybara::Selenium::Driver.new(app, browser: :chrome, options: options)
end

module BrowserDownloads
  DIRECTORY = Dir.mktmpdir('navody-downloads')
  at_exit { FileUtils.remove_entry(DIRECTORY) }
end

Capybara.configure do |config|
  config.default_max_wait_time = 2
  config.javascript_driver = :chrome
  config.server = :puma, { Silent: true }

  # https://stackoverflow.com/questions/598933/how-do-i-change-the-default-www-example-com-domain-for-testing-in-rails
  config.default_host = "http://localhost:3000"
end

RSpec.configure do |c|
  c.before(:each, type: :feature) do
    default_url_options[:host] = "localhost:3000"
  end
end
