# frozen_string_literal: true

# Searchlight's Ask AI form with the AI icon in the question field. On narrow screens the
# icon takes the place of the Send button's text instead.
class AiSearchBarComponent < Searchlight::AiSearchBarComponent
  # ViewComponent uses these when the prepend and search_button slots aren't filled.
  def default_prepend
    render Searchlight::AiIconComponent.new(classes: "ai-prompt-icon")
  end

  def default_search_button
    label = t("searchlight.question_field.submit")
    tag.button(class: "btn btn-primary search-btn", type: "submit", id: "ai-question-submit", aria: { label: }) do
      safe_join([ render(Searchlight::AiIconComponent.new(classes: "ai-submit-icon")),
                  tag.span(label, class: "submit-search-text") ])
    end
  end
end
