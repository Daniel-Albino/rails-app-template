# =============================================================================
# spec/requests/content_security_policy_spec.rb
# The CSP nonce must exist on a visitor's very first page (no session cookie
# yet) and match the nonce rendered in the layout, or the browser blocks the
# importmap and every inline script. Goes through the full middleware stack
# (the CSP header is added by a middleware), using a throwaway route.
# =============================================================================

require "rails_helper"

class CspProbeController < ApplicationController
  def index
    render html: "", layout: "application"
  end
end

RSpec.describe "Content Security Policy" do
  before do
    Rails.application.routes.draw { get "/__csp_probe", to: "csp_probe#index" }
  end

  after { Rails.application.reload_routes! }

  def header_nonce
    response.headers["Content-Security-Policy"][/'nonce-([^']+)'/, 1]
  end

  def meta_nonce
    response.body[/<meta name="csp-nonce" content="([^"]*)"/, 1]
  end

  it "sends a non-empty nonce on the first request" do
    get "/__csp_probe"
    expect(header_nonce).to be_present
  end

  it "renders the same nonce in the layout as in the header" do
    get "/__csp_probe"
    expect(meta_nonce).to eq(header_nonce)
  end

  it "keeps the nonce stable across requests of the same session (Turbo Drive)" do
    get "/__csp_probe"
    first_nonce = header_nonce
    get "/__csp_probe"
    expect(header_nonce).to eq(first_nonce)
  end

  it "allows nonced styles (Turbo progress bar)" do
    get "/__csp_probe"
    style_src = response.headers["Content-Security-Policy"][/style-src [^;]*/]
    expect(style_src).to include("'nonce-#{header_nonce}'")
  end
end
