require "rails_helper"

RSpec.describe "Open leaderboard", type: :system do
  fixtures :clubs, :members, :member_data_keys, :users

  it "shows the new order and the result while the board stays open" do
    Capybara.using_session(:viewer) do
      sign_in_through_the_form(users(:viewer))
      expect(page).to have_css("#club-leaderboard tbody tr:first-child td:nth-child(2)", text: "One")
      expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)
      open_recent_results
      expect(page).to have_css("details.recent-results[open]")
    end

    Capybara.using_session(:secretary) do
      sign_in_through_the_form(users(:secretary))
      visit new_match_path
      select "2. Two Player", from: "First player"
      select "1. One Player", from: "Second player"
      choose "First player wins"
      click_button "Record match"
      expect(page).to have_content("Two Player beat One Player.")
    end

    Capybara.using_session(:viewer) do
      expect(page).to have_css("#club-leaderboard tbody tr:first-child td:nth-child(2)", text: "Two", wait: 5)
      expect(page).to have_css("details.recent-results[open]")
      expect(page).to have_css(".result-sentence", text: "Two Player beat One Player.")
      expect(page).to have_content("Moved from 2nd to 1st")
      expect(page).to have_content("Moved from 1st to 2nd")
    end
  end

  it "keeps the ladder it already shows when an older refresh arrives later" do
    Capybara.using_session(:viewer) do
      sign_in_through_the_form(users(:viewer))
      expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)
      page.execute_script(<<~JS)
        document.getElementById("club-ladder").setAttribute("data-board-version", "99999999999999999999")
        document.getElementById("recent-results-body").setAttribute("data-board-version", "99999999999999999999")
        document.addEventListener("turbo:before-stream-render", () => {
          document.body.dataset.sawRefresh = "yes"
        })
      JS
    end

    Capybara.using_session(:secretary) do
      sign_in_through_the_form(users(:secretary))
      visit new_match_path
      select "2. Two Player", from: "First player"
      select "1. One Player", from: "Second player"
      choose "First player wins"
      click_button "Record match"
      expect(page).to have_content("Two Player beat One Player.")
    end

    Capybara.using_session(:viewer) do
      expect(page).to have_css("body[data-saw-refresh]", visible: :all, wait: 5)
      expect(page).to have_css("#club-leaderboard tbody tr:first-child td:nth-child(2)", text: "One")
    end
  end

  it "closes the open board on the device that signs out and leaves another device open" do
    Capybara.using_session(:viewer_phone) do
      sign_in_through_the_form(users(:viewer))
      expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)
      expect(page).to have_css("#club-leaderboard tbody tr:first-child td:nth-child(2)", text: "One")
    end

    board = nil
    Capybara.using_session(:viewer_laptop) do
      sign_in_through_the_form(users(:viewer))
      expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)
      board = page.open_new_window
      page.within_window(board) do
        visit root_path
        expect(page).to have_css("h1", text: "Leaderboard")
        expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)
      end

      click_button "Sign out"
      expect(page).to have_css("h1", text: "Sign in to your club")
      page.within_window(board) do
        expect(page).to have_no_css("turbo-cable-stream-source[connected]", visible: :all, wait: 5)
      end
    end

    Capybara.using_session(:secretary) do
      sign_in_through_the_form(users(:secretary))
      visit new_match_path
      select "2. Two Player", from: "First player"
      select "1. One Player", from: "Second player"
      choose "First player wins"
      click_button "Record match"
      expect(page).to have_content("Two Player beat One Player.")
    end

    Capybara.using_session(:viewer_phone) do
      expect(page).to have_css("#club-leaderboard tbody tr:first-child td:nth-child(2)", text: "Two", wait: 5)
    end

    Capybara.using_session(:viewer_laptop) do
      page.within_window(board) do
        expect(page).to have_css("#club-leaderboard tbody tr:first-child td:nth-child(2)", text: "One")
        expect(page).to have_no_css("turbo-cable-stream-source[connected]", visible: :all)
      end
    end
  end

  it "shows a new player, then a wide upset, on the open board" do
    extend_ladder_to(16)

    Capybara.using_session(:viewer) do
      sign_in_through_the_form(users(:viewer))
      expect(page).to have_css("#club-leaderboard tbody tr", count: 16)
      expect(page).to have_no_link("Record a match")
      expect(page).to have_css("turbo-cable-stream-source[connected]", visible: :all)
      open_recent_results
      expect(page).to have_css("details.recent-results[open]")
    end

    Capybara.using_session(:secretary) do
      sign_in_through_the_form(users(:secretary))
      click_link "Members"
      click_link "Add a member"
      fill_in "Name", with: "Ada"
      fill_in "Surname", with: "Lovelace"
      fill_in "Email", with: "ada@netstockcc.example"
      # This Chrome build does not accept typed text in a date field.
      birthday = find_field("Birthday")
      page.execute_script("arguments[0].value = arguments[1]", birthday, "1990-12-03")
      click_button "Add member"
      expect(page).to have_content("Ada Lovelace joined the ladder at rank 17")
    end

    Capybara.using_session(:viewer) do
      expect(page).to have_css("#club-leaderboard tbody tr", count: 17, wait: 5)
      expect(page).to have_css("#club-leaderboard tbody tr:last-child td:nth-child(2)", exact_text: "Ada")
      expect(find("#club-leaderboard tbody tr", text: "Rank10")).to have_css("td:nth-child(1)", exact_text: "10")
    end

    Capybara.using_session(:secretary) do
      visit new_match_path
      select "10. Rank10 Player", from: "First player"
      select "16. Rank16 Player", from: "Second player"
      choose "Second player wins"
      click_button "Record match"
      expect(page).to have_content("Rank16 Player beat Rank10 Player.")
      expect(page).to have_content("Moved from 10th to 11th")
      expect(page).to have_content("Moved from 16th to 13th")
    end

    Capybara.using_session(:viewer) do
      expect(page).to have_css("#club-leaderboard tbody tr", count: 17, wait: 5)
      rank10 = find("#club-leaderboard tbody tr", text: "Rank10")
      rank16 = find("#club-leaderboard tbody tr", text: "Rank16")
      expect(rank10).to have_css("td:nth-child(1)", exact_text: "11")
      expect(rank16).to have_css("td:nth-child(1)", exact_text: "13")
      expect(page).to have_css("#club-leaderboard tbody tr:last-child td:nth-child(2)", exact_text: "Ada")
      expect(page).to have_no_text("ada@netstockcc.example")
      expect(page).to have_css("details.recent-results[open]")
      expect(page).to have_content("Rank16 Player beat Rank10 Player.")
      expect(page).to have_content("Moved from 10th to 11th")
      expect(page).to have_content("Moved from 16th to 13th")

      page.current_window.resize_to(390, 844)
      page.save_screenshot(Rails.root.join("tmp/leaderboard-mobile.png"))
      expect(page).to have_css("h1", text: "Leaderboard")
      expect(page).to have_css("#club-leaderboard")

      page.current_window.resize_to(1280, 800)
      page.save_screenshot(Rails.root.join("tmp/leaderboard-desktop.png"))

      visit new_match_path
      expect(page).to have_no_button("Record match")
      expect(page).to have_no_field("First player")
    end
  end

  def sign_in_through_the_form(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: "password"
    click_button "Sign in"
    expect(page).to have_css("h1", text: "Leaderboard")
  end

  # The driver's click does not open this disclosure. A click in the page does.
  def open_recent_results
    summary = find("summary", text: "Recent results")
    page.execute_script("arguments[0].click()", summary)
  end

  def extend_ladder_to(count)
    club = clubs(:netstock)
    while club.members.active.maximum(:rank).to_i < count
      rank = club.members.active.maximum(:rank).to_i + 1
      club.members.create!(
        name: "Rank#{rank}",
        surname: "Player",
        email: "rank#{rank}@netstockcc.example",
        birthday: Date.new(1990, 1, rank)
      )
    end
  end
end
