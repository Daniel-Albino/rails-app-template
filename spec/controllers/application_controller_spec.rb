# =============================================================================
# spec/controllers/application_controller_spec.rb
# Locale switching shared by every controller.
# =============================================================================

require "rails_helper"

RSpec.describe ApplicationController, type: :controller do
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

  it "restores the previous locale after the request" do
    expect { get :index }.not_to(change { I18n.locale })
  end
end
