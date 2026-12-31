# frozen_string_literal: true

class SkipLinkComponent < Searchlight::SkipLinkComponent
  # The documentation page has no search bar
  def link_to_search
    super unless helpers.controller_name == "documentation"
  end
end
