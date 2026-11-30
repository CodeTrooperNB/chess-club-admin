require "capybara/selenium/driver_specializations/chrome_driver"

# Chrome 158 rejects a wildcard when a browser spec clears its cookies.
# Clear those cookies directly instead.
module ChromeSessionReset
  private
    def execute_cdp(cmd, params = {})
      return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super("Network.clearBrowserCookies")
      return unless params[:storageTypes].to_s.include?("local_storage")

      origin = Capybara.current_session.server&.base_url
      super(cmd, { origin: origin, storageTypes: "local_storage" }) if origin
    end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeSessionReset)
