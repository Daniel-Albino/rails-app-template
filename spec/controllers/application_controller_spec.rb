# =============================================================================
# spec/controllers/application_controller_spec.rb
# Locale switching shared by every controller.
# =============================================================================

require "rails_helper"

RSpec.describe ApplicationController do
  controller do
    def index
      render plain: I18n.locale
    end
  end

  it "uses the default locale when none is given" do
    get :index
    expect(response.body).to eq(I18n.default_locale.to_s)
  end

  it "falls back to the default locale for an unknown locale instead of raising" do
    get :index, params: { locale: "xx" }
    expect(response.body).to eq(I18n.default_locale.to_s)
  end

  context "with a second available locale" do
    around do |example|
      original = I18n.available_locales
      I18n.available_locales = %i[en pt]
      example.run
    ensure
      I18n.available_locales = original
    end

    it "uses the requested locale during the request" do
      get :index, params: { locale: "pt" }
      expect(response.body).to eq("pt")
    end

    it "restores the previous locale after the request" do
      get :index, params: { locale: "pt" }
      expect(I18n.locale).to eq(:en)
    end
  end
end
