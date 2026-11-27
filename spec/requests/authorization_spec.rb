require "rails_helper"

RSpec.describe "Authorisation", type: :request do
  fixtures :clubs, :members, :users

  # Leaderboard is every signed-in role. Member and match writes are secretary. Staff management is admin.
  ACCESS = {
    leaderboard: %i[ viewer secretary admin ],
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
          expect(response).to have_http_status(kind == :leaderboard ? :ok : :no_content), "#{verb.upcase} #{path}"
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

    expect { post users_path, params: { email_address: "extra@bracknell.example", role: "admin" } }.not_to change(User, :count)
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
      [ :post, members_path, :members ],
      [ :patch, member_path(member), :members ],
      [ :put, member_path(member), :members ],
      [ :delete, member_path(member), :members ],
      [ :post, matches_path, :matches ],
      [ :get, users_path, :users ],
      [ :post, users_path, :users ],
      [ :patch, user_path(staff), :users ],
      [ :put, user_path(staff), :users ],
      [ :delete, user_path(staff), :users ]
    ]
  end

  def snapshot
    member = members(:one)
    [ Member.count, Match.count, User.count, member.reload.attributes ]
  end
end
