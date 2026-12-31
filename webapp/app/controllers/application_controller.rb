class ApplicationController < ActionController::Base
  # Adds a few additional behaviors into the application controller
  include Blacklight::Controller
  include Authentication
  include Searchlight::Controller
  layout :determine_layout if respond_to? :layout

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  layout "application"

  private

  # Builds the ChunkPolicy
  def searchlight_authorization_context
    { authenticated: authenticated? }
  end

  def searchlight_login_url(return_to:)
    login_path(return_to:)
  end
end
