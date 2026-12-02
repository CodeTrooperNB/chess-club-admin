require "rails_helper"

RSpec.describe "Security checklist", type: :request do
  fixtures :clubs, :members, :member_data_keys, :users

  it "does not apply a posted rank when a player is edited" do
    sign_in_as users(:secretary)
    member = members(:four)

    patch member_path(member), params: {
      member: { name: "Renamed", surname: "Player", rank: 1 }
    }

    expect_saved_edit(member)
    expect(member.rank).to eq(4)
    expect(members(:one).reload.rank).to eq(1)
  end

  it "does not apply a posted games played when a player is edited" do
    sign_in_as users(:secretary)
    member = members(:four)

    patch member_path(member), params: {
      member: { name: "Renamed", surname: "Player", games_played: 8 }
    }

    expect_saved_edit(member)
    expect(member.games_played).to eq(0)
  end

  it "does not move an edited player when a posted edit names another club" do
    sign_in_as users(:secretary)
    member = members(:four)

    patch member_path(member), params: {
      member: { name: "Renamed", surname: "Player", club_id: clubs(:reading).id }
    }

    expect_saved_edit(member)
    expect(member.club).to eq(clubs(:netstock))
  end

  it "does not take an edited player off the ladder when a posted edit includes a removal" do
    sign_in_as users(:secretary)
    member = members(:four)

    patch member_path(member), params: {
      member: { name: "Renamed", surname: "Player", removed_at: Time.current }
    }

    expect_saved_edit(member)
    expect(member.removed_at).to be_nil
    expect(member.rank).to eq(4)
  end

  it "does not replace the stored email when a posted edit includes ciphertext" do
    sign_in_as users(:secretary)
    member = members(:four)
    email_ciphertext = stored_ciphertext(member, :email_ciphertext)

    patch member_path(member), params: {
      member: { name: "Renamed", surname: "Player", email_ciphertext: "renamed@netstockcc.example" }
    }

    expect_saved_edit(member)
    expect(stored_ciphertext(member, :email_ciphertext)).to eq(email_ciphertext)
    expect(member.email).to eq("four@netstockcc.example")
  end

  it "does not replace the stored birthday when a posted edit includes ciphertext" do
    sign_in_as users(:secretary)
    member = members(:four)
    birthday_ciphertext = stored_ciphertext(member, :birthday_ciphertext)

    patch member_path(member), params: {
      member: { name: "Renamed", surname: "Player", birthday_ciphertext: "1800-01-01" }
    }

    expect_saved_edit(member)
    expect(stored_ciphertext(member, :birthday_ciphertext)).to eq(birthday_ciphertext)
    expect(member.birthday).to eq(Date.new(1990, 1, 1))
  end

  it "does not replace the blind index when a posted edit includes one" do
    sign_in_as users(:secretary)
    member = members(:four)
    email_bindex = Member.where(id: member.id).pick(:email_bindex)

    patch member_path(member), params: {
      member: { name: "Renamed", surname: "Player", email_bindex: "renamed@netstockcc.example" }
    }

    expect_saved_edit(member)
    expect(Member.where(id: member.id).pick(:email_bindex)).to eq(email_bindex)
  end

  it "rejects a member save that has no authenticity token" do
    sign_in_as users(:secretary)

    with_forgery_protection do
      get new_member_path

      expect {
        post members_path, params: {
          member: { name: "Forged", surname: "Player", email: "forged@netstockcc.example", birthday: "1990-12-03" }
        }
      }.not_to change(Member, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  it "saves a member when the form sends its authenticity token" do
    sign_in_as users(:secretary)

    with_forgery_protection do
      get new_member_path
      token = Nokogiri::HTML(response.body).at_css('form.member-form input[name="authenticity_token"]')["value"]

      expect {
        post members_path, params: {
          member: { name: "Ada", surname: "Lovelace", email: "ada-token@netstockcc.example", birthday: "1990-12-03" },
          authenticity_token: token
        }
      }.to change(Member, :count).by(1)
      expect(response).to redirect_to(members_path)
      expect(Member.order(:id).last.rank).to eq(7)
    end
  end

  it "sends an enforced content security policy and does not allow an inline script" do
    sign_in_as users(:viewer)

    get leaderboard_path

    expect(response).to have_http_status(:ok)
    expect(response.headers["Content-Security-Policy-Report-Only"]).to be_nil
    policy = response.headers["Content-Security-Policy"]
    expect(policy).to be_a(String)
    expect(policy).to include("default-src 'self' https:")
    expect(policy).to include("object-src 'none'")
    expect(policy).to include("script-src 'self' https:")
    expect(policy).to include("style-src 'self' https:")
    expect(policy).not_to include("unsafe-inline")
    expect(policy).not_to include("unsafe-eval")

    nonce = policy[/script-src [^;]*'nonce-([^']+)'/, 1]
    expect(nonce).to be_present
    script = Nokogiri::HTML(response.body).at_css('script[type="importmap"]')
    expect(script["nonce"]).to eq(nonce)
  end

  it "does not link a visitor to a member or a match from the sign-in page" do
    get new_session_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to match(%r{/members/\d|/matches/\d})
  end

  it "does not link a visitor to a member or a match from the password reset page" do
    get new_password_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to match(%r{/members/\d|/matches/\d})
  end

  it "keeps club links off sign in and password reset when someone is already signed in" do
    secretary = users(:secretary)
    sign_in_as secretary

    get new_session_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Sign in to your club")
    expect(response.body).to include("Club ladder &amp; results")
    expect_no_club_navigation

    get new_password_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Forgot your password?")
    expect_no_club_navigation

    get edit_password_path(secretary.password_reset_token)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Choose a new password")
    expect(response.body).not_to include(secretary.email_address)
    expect_no_club_navigation
  end

  it "does not show a member or a match on the health check" do
    get "/up"

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to match(%r{/members/\d|/matches/\d})
  end

  it "does not show a member id, a match id, an email, or a birthday on the leaderboard" do
    sign_in_as users(:viewer)

    get leaderboard_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to match(%r{/members/\d|/matches/\d})
    expect(response.body).not_to include("one@netstockcc.example")
    expect(response.body).not_to include("1990-01-01")
  end

  def expect_no_club_navigation
    expect(response.body).not_to include(%(href="#{members_path}"))
    expect(response.body).not_to include(%(href="#{export_leaderboard_path}"))
    expect(response.body).not_to include(%(href="#{new_match_path}"))
    expect(response.body).not_to include(%(href="#{users_path}"))
    expect(response.body).not_to include("Download the ladder")
    expect(response.body).not_to include("Record a match")
    expect(response.body).not_to include("Signed in as")
    expect(response.body).not_to include('aria-label="Club"')
    expect(response.body).not_to include("account-menu")
  end

  def expect_saved_edit(member)
    expect(response).to redirect_to(members_path)
    expect(flash[:notice]).to eq("Renamed Player was updated.")
    member.reload
    expect(member.name).to eq("Renamed")
  end

  def stored_ciphertext(member, column)
    Member.where(id: member.id).pick(column).b
  end

  def with_forgery_protection
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end
end
