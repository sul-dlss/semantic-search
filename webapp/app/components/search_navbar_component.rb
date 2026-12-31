# frozen_string_literal: true

# Searchlight's search bar, except the home page shows it in a card over a hero image.
class SearchNavbarComponent < Searchlight::SearchNavbarComponent
  def render?
    helpers.controller_name != "documentation"
  end

  def home?
    helpers.controller_name == "catalog" && helpers.action_name == "index" && !helpers.has_search_parameters?
  end
end
