# frozen_string_literal: true

class SearchBarComponent < Searchlight::SearchBarComponent
  # Blacklight's button without its icon, because the SUL component library draws one.
  # ViewComponent uses this when the search_button slot isn't filled.
  def default_search_button
    tag.button(class: "btn btn-primary search-btn", type: "submit", id: "#{@prefix}search",
               aria: { label: scoped_t("submit") }) do
      tag.span(scoped_t("submit"), class: "submit-search-text")
    end
  end
end
