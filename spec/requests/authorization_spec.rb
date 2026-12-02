require "rails_helper"

RSpec.describe "Authorisation", type: :request do
  fixtures :clubs, :members, :member_data_keys, :users

  # Leaderboard is every signed-in role. Members and matches are secretary. Staff management is admin.
  ACCESS = {
    leaderboard: %i[ viewer secretary admin ],
    export: %i[ secretary ],
    members: %i[ secretary ],
    matches: %i[ secretary ],
    users: %i[ admin ]
  }.freeze

  %i[ viewer secretary admin ].each do |role|
    it "matches the permission grid for #{role}" do
      sign_in_as users(role)

      grid.each do |verb, path, kind|
        before = snapshot

        public_send(verb, path)

        if ACCESS.fetch(kind).include?(role)
          expect(response).to have_http_status(allowed_status(verb, kind)), "#{verb.upcase} #{path}"
        else
          expect(response).to have_http_status(:forbidden), "#{verb.upcase} #{path}"
          expect(snapshot).to eq(before), "#{verb.upcase} #{path} changed the database"
        end
      end
    end
  end

  it "refuses a viewer who posts a match or a member change and leaves the database unchanged" do
    sign_in_as users(:viewer)
    member = members(:one)
    before = member.attributes.dup

    expect { post matches_path }.not_to change(Match, :count)
    expect(response).to have_http_status(:forbidden)

    expect { post members_path, params: { name: "New", surname: "Player", rank: 1 } }.not_to change(Member, :count)
    expect(response).to have_http_status(:forbidden)

    patch member_path(member), params: { name: "Changed", rank: 9 }
    expect(response).to have_http_status(:forbidden)
    expect(member.reload.attributes).to eq(before)

    delete member_path(member)
    expect(response).to have_http_status(:forbidden)
    expect(member.reload.attributes).to eq(before)
  end

  it "refuses an admin who posts a match or a member change and leaves the database unchanged" do
    sign_in_as users(:admin)
    member = members(:one)
    before = member.attributes.dup

    expect { post matches_path }.not_to change(Match, :count)
    expect(response).to have_http_status(:forbidden)

    expect { post members_path }.not_to change(Member, :count)
    expect(response).to have_http_status(:forbidden)

    patch member_path(member), params: { name: "Changed" }
    expect(response).to have_http_status(:forbidden)
    expect(member.reload.attributes).to eq(before)

    delete member_path(member)
    expect(response).to have_http_status(:forbidden)
    expect(member.reload.removed_at).to be_nil
  end

  it "refuses a secretary who manages staff and leaves the users unchanged" do
    sign_in_as users(:secretary)
    staff = users(:viewer)
    before = staff.attributes.dup

    expect { post users_path, params: { email_address: "extra@netstockcc.example", role: "admin" } }.not_to change(User, :count)
    expect(response).to have_http_status(:forbidden)

    patch user_path(staff), params: { role: "admin" }
    expect(response).to have_http_status(:forbidden)
    expect(staff.reload.attributes).to eq(before)

    expect { delete user_path(staff) }.not_to change(User, :count)
    expect(response).to have_http_status(:forbidden)
  end

  def grid
    member = members(:one)
    staff = users(:viewer)

    [
      [ :get, root_path, :leaderboard ],
      [ :get, leaderboard_path, :leaderboard ],
      [ :get, export_leaderboard_path, :export ],
      [ :get, members_path, :members ],
      [ :get, new_member_path, :members ],
      [ :get, edit_member_path(member), :members ],
      [ :post, members_path, :members ],
      [ :patch, member_path(member), :members ],
      [ :put, member_path(member), :members ],
      [ :delete, member_path(member), :members ],
      [ :get, new_match_path, :matches ],
      [ :post, matches_path, :matches ],
      [ :get, users_path, :users ],
      [ :get, new_user_path, :users ],
      [ :get, edit_user_path(staff), :users ],
      [ :post, users_path, :users ],
      [ :patch, user_path(staff), :users ],
      [ :put, user_path(staff), :users ],
      [ :delete, user_path(staff), :users ]
    ]
  end

  def allowed_status(verb, kind)
    return :ok if kind == :leaderboard || kind == :export
    return :redirect if verb == :delete && (kind == :members || kind == :users)
    return :ok if verb == :get

    :unprocessable_content
  end

  def snapshot
    member = members(:one)
    [ Member.count, Match.count, User.count, member.reload.attributes ]
  end
end
