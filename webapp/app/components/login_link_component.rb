# frozen_string_literal: true

# The header's login link, or the logged-in user's email and a logout link.
class LoginLinkComponent < ViewComponent::Base
  # @param authenticated [Boolean] whether the user has logged in
  # @param email [String, nil] the user's email; nil when the gateway didn't pass one at login
  def initialize(authenticated:, email:)
    super()
    @authenticated = authenticated
    @email = email
  end

  attr_reader :email

  def authenticated?
    @authenticated
  end
end
