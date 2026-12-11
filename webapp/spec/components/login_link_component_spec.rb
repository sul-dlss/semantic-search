# frozen_string_literal: true

require "rails_helper"

RSpec.describe LoginLinkComponent, type: :component do
  it "links to login when not authenticated" do
    render_inline(described_class.new(authenticated: false, email: nil))

    expect(page).to have_link "Login", href: "/webauth/login"
    expect(page).to have_no_link "Logout"
  end

  it "shows the user's email and links to logout when authenticated" do
    render_inline(described_class.new(authenticated: true, email: "jdoe@stanford.edu"))

    expect(page).to have_text "jdoe@stanford.edu"
    expect(page).to have_link "Logout", href: "/webauth/logout"
    expect(page).to have_no_link "Login"
  end

  it "links to logout without an email when the gateway passed none" do
    render_inline(described_class.new(authenticated: true, email: nil))

    expect(page).to have_css "span.navbar-text", count: 0
    expect(page).to have_link "Logout", href: "/webauth/logout"
  end
end
