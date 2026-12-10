# =============================================================================
# spec/requests/pwa_spec.rb
# PWA routes render their templates (app/views/pwa).
# =============================================================================

require "rails_helper"

RSpec.describe "PWA", type: :request do
  it "serves the manifest" do
    get "/manifest.json"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include("name", "icons")
  end

  it "serves the service worker" do
    get "/service-worker.js"
    expect(response).to have_http_status(:ok)
  end
end
