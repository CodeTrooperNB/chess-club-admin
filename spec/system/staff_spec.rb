require "rails_helper"

RSpec.describe "Staff screens", type: :system do
  fixtures :clubs, :users

  it "lets an admin add, correct, and remove another account" do
    sign_in_through_the_form(users(:admin))
    expect(page).to have_link("Staff")
    expect(page).to have_no_link("Members")

    click_link "Staff"
    expect(page).to have_css("h1", text: "Staff")
    expect(page).to have_no_content("This is you")
    within("tr", text: "admin@netstockcc.example") do
      expect(page).to have_link("Edit")
      expect(page).to have_no_button("Remove")
      click_link "Edit"
    end
    expect(page).to have_css("h1", text: "Edit staff account")
    expect(page).to have_field("Email", with: "admin@netstockcc.example")
    expect(page).to have_content("You cannot remove yourself")
    click_link "Cancel"

    click_link "Add a staff account"
    fill_in "Email", with: "guest@netstockcc.example"
    select "Viewer", from: "Role"
    fill_in "Password", with: "opening-password"
    fill_in "Confirm password", with: "opening-password"
    click_button "Add staff account"

    expect(page).to have_content("guest@netstockcc.example can sign in.")
    expect(page).to have_content("Viewer")

    within("tr", text: "guest@netstockcc.example") { click_link "Edit" }
    select "Secretary", from: "Role"
    click_button "Save changes"
    expect(page).to have_content("guest@netstockcc.example was updated.")
    expect(page).to have_content("Secretary")

    within("tr", text: "guest@netstockcc.example") { click_link "Edit" }
    fill_in "New password", with: "asked-password"
    fill_in "Confirm new password", with: "different"
    click_button "Save changes"
    expect(page).to have_content("Could not save this staff account.")

    fill_in "New password", with: "asked-password"
    fill_in "Confirm new password", with: "asked-password"
    click_button "Save changes"
    expect(page).to have_content("They need the new password to sign in.")

    page.current_window.resize_to(1280, 800)
    page.save_screenshot(Rails.root.join("tmp/staff-desktop.png"))
    page.current_window.resize_to(375, 812)
    page.save_screenshot(Rails.root.join("tmp/staff-mobile.png"))
    page.current_window.resize_to(1280, 800)

    sign_out_through_the_menu
    fill_in "Email address", with: "guest@netstockcc.example"
    fill_in "Password", with: "opening-password"
    click_button "Sign in"
    expect(page).to have_content("Try another email address or password.")

    fill_in "Email address", with: "guest@netstockcc.example"
    fill_in "Password", with: "asked-password"
    click_button "Sign in"
    expect(page).to have_css("h1", text: "Club ladder")
    expect(page).to have_link("Members")
    expect(page).to have_no_link("Staff")

    sign_out_through_the_menu
    sign_in_through_the_form(users(:admin))
    click_link "Staff"
    accept_confirm do
      within("tr", text: "guest@netstockcc.example") { click_button "Remove" }
    end
    expect(page).to have_content("guest@netstockcc.example can no longer sign in.")
    expect(page).to have_no_css("tr", text: "guest@netstockcc.example")
    expect(page).to have_css("tr", text: "admin@netstockcc.example")
  end

  it "does not offer staff management to a secretary" do
    sign_in_through_the_form(users(:secretary))
    expect(page).to have_no_link("Staff")
    expect(page).to have_link("Members")
  end

  def sign_in_through_the_form(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: "password"
    click_button "Sign in"
    expect(page).to have_css("h1", text: "Club ladder")
  end

  def sign_out_through_the_menu
    find(".account-menu summary").click
    click_button "Sign out"
    expect(page).to have_css("h1", text: "Sign in")
  end
end
