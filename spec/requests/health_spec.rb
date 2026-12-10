# =============================================================================
# spec/requests/health_spec.rb
# Health check endpoint (real database and Redis, no stubs on the happy path).
# =============================================================================

require "rails_helper"

RSpec.describe "Health Check", type: :request do
  describe "GET /health" do
    context "when the database and Redis are reachable" do
      before { get "/health" }

      it "returns HTTP 200" do
        expect(response).to have_http_status(:ok)
      end

      it "reports every check as healthy" do
        expect(response.parsed_body).to eq(
          "status" => "ok",
          "checks" => { "database" => true, "redis" => true }
        )
      end
    end

    context "when Redis is down" do
      before do
        allow(Sidekiq).to receive(:redis).and_raise(RedisClient::CannotConnectError)
        get "/health"
      end

      it "returns HTTP 503" do
        expect(response).to have_http_status(:service_unavailable)
      end

      it "reports the failing check" do
        expect(response.parsed_body).to include(
          "status" => "error",
          "checks" => { "database" => true, "redis" => false }
        )
      end
    end
  end
end
