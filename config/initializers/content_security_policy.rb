# =============================================================================
# config/initializers/content_security_policy.rb
# Content Security Policy - protects against XSS and script injection.
# https://guides.rubyonrails.org/security.html#content-security-policy-header
# =============================================================================

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self, :https
    policy.font_src :self, :https, :data
    policy.img_src :self, :https, :data
    policy.object_src :none
    policy.script_src :self, :https
    policy.style_src :self, :https
    # Action Cable uses wss:// in production (covered by :self + https), but the
    # dev server runs on plain ws://localhost.
    policy.connect_src :self, :https, "ws://localhost:#{ENV.fetch('APP_PORT', 3000)}" if Rails.env.development?
  end

  # Nonce for the importmap, inline scripts and the inline <style> Turbo injects
  # for its progress bar (read from csp_meta_tag).
  # - Stable per session, not random per request: Turbo Drive swaps pages
  #   without reloading, so the first page's CSP header must keep accepting it.
  # - Stored in the session instead of using session.id: the session id is nil
  #   on a visitor's first request (no cookie yet), which gave an empty nonce
  #   and blocked every script on the first page.
  config.content_security_policy_nonce_generator = lambda do |request|
    request.session[:csp_nonce] ||= SecureRandom.base64(16)
  end
  config.content_security_policy_nonce_directives = %w[script-src style-src]
end
