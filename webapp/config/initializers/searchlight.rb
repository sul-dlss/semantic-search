# frozen_string_literal: true

Rails.application.configure do
  config.searchlight.collection_name = "the Stanford Libraries digital collections"
  config.searchlight.mcp_server_name = "semantic-search"
  config.searchlight.chunk_policy = "ChunkPolicy"
  # Druids
  config.searchlight.identifier_patterns = [ /\A[a-z]{2}\d{3}[a-z]{2}\d{4}\z/i ]

  config.searchlight.llm.api_base = ENV["LITELLM_API_BASE"]
  config.searchlight.llm.api_key = ENV["LITELLM_API_KEY"]
  config.searchlight.llm.chat_model = ENV["LITELLM_CHAT_MODEL"]
  config.searchlight.llm.embedding_model = ENV.fetch("LITELLM_EMBEDDING_MODEL", "gemini-embedding-2")
end
