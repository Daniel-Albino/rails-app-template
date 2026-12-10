# =============================================================================
# app/controllers/application_controller.rb
# CSRF protection is on by default (config.load_defaults).
# =============================================================================

class ApplicationController < ActionController::Base
  # Only allow browsers supporting webp images, web push, badges, import maps,
  # CSS nesting and CSS :has. Old browsers get public/406-unsupported-browser.html.
  allow_browser versions: :modern, block: :render_unsupported_browser

  # Changes to the importmap invalidate the ETag of HTML responses.
  stale_when_importmap_changes

  around_action :switch_locale

  private

  # with_locale restores the previous locale after the request, so it never
  # leaks into the next request served by the same Puma thread.
  # Unknown locales (?locale=xx) fall back to the default instead of raising.
  def switch_locale(&)
    # Optional param: params.expect would answer 400 when it is missing.
    locale = params[:locale].presence_in(I18n.available_locales.map(&:to_s)) || I18n.default_locale # rubocop:disable Rails/StrongParametersExpect
    I18n.with_locale(locale, &)
  end

  # The static 406 page styles itself with an inline <style>, which the app's
  # CSP (no 'unsafe-inline') would block: send that page without a CSP.
  def render_unsupported_browser
    request.content_security_policy = nil
    render file: Rails.public_path.join("406-unsupported-browser.html"), layout: false, status: :not_acceptable
  end

  # API helper - render JSON error response
  def respond_with_error(message, status = :unprocessable_content)
    render json: { error: message }, status: status
  end
end
