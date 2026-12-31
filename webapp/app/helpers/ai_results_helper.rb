module AiResultsHelper
  def render_safari_notice?
    (search_result_documents.any? && has_search_parameters?) || controller_name == "chats"
  end
end
