require "rails_helper"

RSpec.describe "Staff accounts", type: :request do
  fixtures :clubs, :users

  it "lists this club's staff and does not list another club" do
    sign_in_as users(:admin)
    other = User.create!(club: clubs(:reading), email_address: "guest@reading.example", password: "password", role: :viewer)

    get users_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("viewer@netstockcc.example")
    expect(response.body).to include("secretary@netstockcc.example")
    expect(response.body).to include("admin@netstockcc.example")
    expect(response.body).not_to include("This is you")
    expect(response.body).to include(edit_user_path(users(:secretary)))
    expect(response.body).to include(edit_user_path(users(:admin)))
    own_row = Nokogiri::HTML(response.body).css("tr").find { |row| row.text.include?("admin@netstockcc.example") }
    expect(own_row.at_css("form")).to be_nil
    expect(response.body).not_to include(other.email_address)
    expect(response.body).not_to include(users(:admin).password_digest)
    expect(response.body).not_to include("Members")
  end

  it "adds a staff account in this club and that person can sign in" do
    sign_in_as users(:admin)

    expect {
      post users_path, params: {
        user: {
          email_address: "  New.Staff@Netstockcc.Example ",
          role: "secretary",
          password: "opening-password",
          password_confirmation: "opening-password",
          club_id: clubs(:reading).id,
          password_digest: "injected"
        }
      }
    }.to change(User, :count).by(1)

    created = User.find_by!(email_address: "new.staff@netstockcc.example")
    expect(response).to redirect_to(users_path)
    expect(flash[:notice]).to eq("new.staff@netstockcc.example can sign in.")
    expect(created.club).to eq(clubs(:netstock))
    expect(created).to be_secretary
    expect(created.password_digest).not_to eq("injected")
    expect(created.authenticate("opening-password")).to eq(created)

    sign_in_as created, password: "opening-password"
  end

  it "changes the email and role and leaves the password when the password is blank" do
    sign_in_as users(:admin)
    staff = users(:viewer)
    digest = staff.password_digest
    staff.sessions.create!(ip_address: "127.0.0.1", user_agent: "spec")

    get edit_user_path(staff)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Forgot password")
    expect(response.body).not_to include("name=\"user[club_id]\"")
    expect(response.body).not_to include("password_digest")

    patch user_path(staff), params: {
      user: {
        email_address: "viewer.renamed@netstockcc.example",
        role: "secretary",
        password: "",
        password_confirmation: "",
        club_id: clubs(:reading).id
      }
    }

    expect(response).to redirect_to(users_path)
    staff.reload
    expect(staff.email_address).to eq("viewer.renamed@netstockcc.example")
    expect(staff).to be_secretary
    expect(staff.club).to eq(clubs(:netstock))
    expect(staff.password_digest).to eq(digest)
    expect(staff.authenticate("password")).to eq(staff)
    expect(staff.sessions.count).to eq(1)
  end

  it "sets a new password when asked and signs that person out" do
    sign_in_as users(:admin)
    staff = users(:secretary)
    staff.sessions.create!(ip_address: "127.0.0.1", user_agent: "spec")
    admin_sessions = users(:admin).sessions.count

    patch user_path(staff), params: {
      user: {
        email_address: staff.email_address,
        role: "secretary",
        password: "asked-password",
        password_confirmation: "asked-password"
      }
    }

    expect(response).to redirect_to(users_path)
    expect(flash[:notice]).to include("new password")
    expect(staff.reload.authenticate("asked-password")).to eq(staff)
    expect(staff.authenticate("password")).to be false
    expect(staff.sessions).to be_empty
    expect(users(:admin).sessions.count).to eq(admin_sessions)
  end

  it "refuses a mismatched password and a duplicate email" do
    sign_in_as users(:admin)
    staff = users(:viewer)
    digest = staff.password_digest

    patch user_path(staff), params: {
      user: {
        email_address: staff.email_address,
        role: "viewer",
        password: "asked-password",
        password_confirmation: "different"
      }
    }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Could not save this staff account.")
    expect(staff.reload.password_digest).to eq(digest)

    expect {
      post users_path, params: {
        user: {
          email_address: users(:secretary).email_address,
          role: "viewer",
          password: "opening-password",
          password_confirmation: "opening-password"
        }
      }
    }.not_to change(User, :count)
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "refuses an unknown role and a blank password on a new account" do
    sign_in_as users(:admin)
    staff = users(:viewer)

    expect {
      patch user_path(staff), params: {
        user: { email_address: staff.email_address, role: "owner" }
      }
    }.not_to change { staff.reload.attributes }
    expect(response).to have_http_status(:unprocessable_content)

    expect {
      post users_path, params: {
        user: { email_address: "blank@netstockcc.example", role: "viewer", password: "", password_confirmation: "" }
      }
    }.not_to change(User, :count)
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "lets the signed-in admin edit their own account and refuses to remove it" do
    sign_in_as users(:admin)
    admin = users(:admin)
    other_sign_in = admin.sessions.create!(ip_address: "127.0.0.1", user_agent: "other")

    get edit_user_path(admin)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("This is your account")
    expect(response.body).to include("You cannot remove yourself")

    patch user_path(admin), params: {
      user: {
        email_address: "admin.renamed@netstockcc.example",
        role: "admin",
        password: "",
        password_confirmation: ""
      }
    }
    expect(response).to redirect_to(users_path)
    expect(admin.reload.email_address).to eq("admin.renamed@netstockcc.example")
    expect(admin).to be_admin
    expect(admin.authenticate("password")).to eq(admin)

    patch user_path(admin), params: {
      user: {
        email_address: admin.email_address,
        role: "viewer",
        password: "own-password",
        password_confirmation: "own-password"
      }
    }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("The club needs an admin.")
    expect(admin.reload).to be_admin
    expect(admin.authenticate("password")).to eq(admin)
    expect(Session.exists?(other_sign_in.id)).to be true

    patch user_path(admin), params: {
      user: {
        email_address: admin.email_address,
        role: "admin",
        password: "own-password",
        password_confirmation: "own-password"
      }
    }
    expect(response).to redirect_to(users_path)
    expect(flash[:notice]).to include("Your password was updated")
    expect(admin.reload.authenticate("own-password")).to eq(admin)
    expect(Session.exists?(other_sign_in.id)).to be false
    get users_path
    expect(response).to have_http_status(:ok)

    expect { delete user_path(admin) }.not_to change(User, :count)
    expect(response).to redirect_to(users_path)
    expect(flash[:alert]).to eq("You can't remove your own account.")
    expect(admin.reload).to be_admin
  end

  it "sends an admin to the ladder when they give up that role and another admin remains" do
    sign_in_as users(:admin)
    User.create!(club: clubs(:netstock), email_address: "second@netstockcc.example", password: "password", role: :admin)

    patch user_path(users(:admin)), params: {
      user: { email_address: users(:admin).email_address, role: "secretary" }
    }

    expect(response).to redirect_to(root_path)
    expect(users(:admin).reload).to be_secretary
    get users_path
    expect(response).to have_http_status(:forbidden)
  end

  it "removes another account and keeps the signed-in admin" do
    sign_in_as users(:admin)
    staff = users(:viewer)
    staff.sessions.create!(ip_address: "127.0.0.1", user_agent: "spec")

    expect { delete user_path(staff) }.to change(User, :count).by(-1)

    expect(response).to redirect_to(users_path)
    expect(flash[:notice]).to eq("viewer@netstockcc.example can no longer sign in.")
    expect(User.exists?(staff.id)).to be false
    expect(Session.where(user_id: staff.id)).to be_empty
    expect(users(:admin).reload).to be_admin
  end

  it "does not show or change a staff account from another club" do
    sign_in_as users(:admin)
    other = User.create!(club: clubs(:reading), email_address: "guest@reading.example", password: "password", role: :secretary)

    get edit_user_path(other)
    expect(response).to have_http_status(:not_found)

    patch user_path(other), params: { user: { email_address: "changed@reading.example", role: "admin" } }
    expect(response).to have_http_status(:not_found)
    expect(other.reload.email_address).to eq("guest@reading.example")
    expect(other).to be_secretary

    expect { delete user_path(other) }.not_to change(User, :count)
    expect(response).to have_http_status(:not_found)
  end
end
