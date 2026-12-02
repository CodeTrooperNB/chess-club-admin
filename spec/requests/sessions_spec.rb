require "rails_helper"

RSpec.describe "Sessions", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  fixtures :clubs, :users

  it "signs a secretary in and out" do
    sign_in_as users(:secretary)

    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Signed in as secretary")

    delete session_path

    expect(response).to redirect_to(new_session_path)
    expect(cookies[:session_id]).to be_blank

    get root_path
    expect(response).to redirect_to(new_session_path)
  end

  it "closes the open board for this sign-in before the session is deleted" do
    sign_in_as users(:secretary)
    signed_in = users(:secretary).sessions.order(:id).last
    remote = instance_double(ActionCable::RemoteConnections::RemoteConnection, disconnect: nil)
    still_signed_in = nil

    expect(ActionCable.server.remote_connections).to receive(:where).with(
      current_user: users(:secretary),
      session_id: signed_in.id
    ).and_return(remote)
    expect(remote).to receive(:disconnect).with(reconnect: false) do
      still_signed_in = Session.exists?(signed_in.id)
    end

    delete session_path

    expect(still_signed_in).to be true
    expect(Session.exists?(signed_in.id)).to be false
    expect(cookies[:session_id]).to be_blank
    expect(response).to redirect_to(new_session_path)
  end

  it "rejects a wrong password" do
    post session_path, params: { email_address: users(:secretary).email_address, password: "wrong" }

    expect(response).to redirect_to(new_session_path)
    expect(flash[:alert]).to eq("Try another email address or password.")
    expect(cookies[:session_id]).to be_blank
  end

  it "stops session creation after 10 attempts from the same address" do
    email = users(:secretary).email_address

    10.times do
      post session_path, params: { email_address: email, password: "wrong" }
      expect(response).to redirect_to(new_session_path)
      expect(flash[:alert]).to eq("Try another email address or password.")
    end

    expect {
      post session_path, params: { email_address: email, password: "password" }
    }.not_to change(Session, :count)

    expect(response).to redirect_to(new_session_path)
    expect(flash[:alert]).to eq("Try again later.")

    travel 3.minutes + 1.second do
      post session_path, params: { email_address: email, password: "password" }
      expect(response).to redirect_to(root_path)
    end
  end

  it "leaves the health check, sign in, and password reset outside the sign-in wall" do
    get "/up"
    expect(response).to have_http_status(:ok)

    get new_session_path
    expect(response).to have_http_status(:ok)

    get new_password_path
    expect(response).to have_http_status(:ok)

    get edit_password_path("not-a-token")
    expect(response).to redirect_to(new_password_path)

    patch password_path("not-a-token"), params: { password: "new-password", password_confirmation: "new-password" }
    expect(response).to redirect_to(new_password_path)
  end

  it "sends a visitor to sign in for every other app page" do
    visitor_pages.each do |verb, path|
      public_send(verb, path)

      expect(response).to redirect_to(new_session_path), "#{verb.upcase} #{path}"
    end
  end

  it "draws only the app pages the sign-in wall knows about" do
    expect(app_pages).to match_array(known_app_pages)
  end

  def visitor_pages
    [
      [ :get, root_path ],
      [ :get, leaderboard_path ],
      [ :get, export_leaderboard_path ],
      [ :get, members_path ],
      [ :post, members_path ],
      [ :get, new_member_path ],
      [ :get, edit_member_path(1) ],
      [ :patch, member_path(1) ],
      [ :put, member_path(1) ],
      [ :delete, member_path(1) ],
      [ :get, new_match_path ],
      [ :post, matches_path ],
      [ :get, match_path(1) ],
      [ :get, users_path ],
      [ :post, users_path ],
      [ :get, new_user_path ],
      [ :get, edit_user_path(1) ],
      [ :patch, user_path(1) ],
      [ :put, user_path(1) ],
      [ :delete, user_path(1) ],
      [ :delete, session_path ]
    ]
  end

  def known_app_pages
    [
      "GET /",
      "GET /leaderboard",
      "GET /leaderboard/export",
      "GET /members",
      "POST /members",
      "GET /members/new",
      "GET /members/:id/edit",
      "PATCH /members/:id",
      "PUT /members/:id",
      "DELETE /members/:id",
      "GET /matches/new",
      "POST /matches",
      "GET /matches/:id",
      "GET /users",
      "POST /users",
      "GET /users/new",
      "GET /users/:id/edit",
      "PATCH /users/:id",
      "PUT /users/:id",
      "DELETE /users/:id",
      "DELETE /session",
      "GET /up",
      "GET /session/new",
      "POST /session",
      "GET /passwords/new",
      "POST /passwords",
      "GET /passwords/:token/edit",
      "PATCH /passwords/:token",
      "PUT /passwords/:token"
    ]
  end

  def app_pages
    Rails.application.routes.routes.filter_map { |route|
      path = route.path.spec.to_s.delete_suffix("(.:format)")
      next if path.start_with?("/rails") || path.include?("historical_location")

      verb = route.verb.to_s
      next if verb.empty?

      verb = verb.delete("^$/") if verb.start_with?("^")
      "#{verb} #{path}"
    }
  end
end
