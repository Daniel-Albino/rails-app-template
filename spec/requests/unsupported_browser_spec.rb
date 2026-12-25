# =============================================================================
# spec/requests/unsupported_browser_spec.rb
# allow_browser versions: :modern answers old browsers with the static 406
# page, which styles itself inline: it must be sent without the app's CSP.
# Uses a throwaway route that goes through ApplicationController.
# =============================================================================

require "rails_helper"

class BrowserProbeController < ApplicationController
  def index
    render plain: "ok"
  end
end

RSpec.describe "Unsupported browsers" do
  before do
    Rails.application.routes.draw { get "/__browser_probe", to: "browser_probe#index" }
  end

  after { Rails.application.reload_routes! }

  def chrome(version)
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/#{version}.0.0.0 Safari/537.36"
  end

  let(:old_chrome) { chrome(100) }
  let(:modern_chrome) { chrome(140) }

  it "serves the 406 page without a CSP header to old browsers" do
    get "/__browser_probe", headers: { "User-Agent" => old_chrome }
    expect(response).to have_http_status(:not_acceptable)
    expect(response.headers).not_to have_key("Content-Security-Policy")
  end

  it "lets modern browsers through, with the CSP header" do
    get "/__browser_probe", headers: { "User-Agent" => modern_chrome }
    expect(response).to have_http_status(:ok)
    expect(response.headers).to have_key("Content-Security-Policy")
  end
end
