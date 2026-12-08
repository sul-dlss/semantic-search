# frozen_string_literal: true

module Chat
  # Pairs broad discovery with a passage search scoped to the best catalog candidates.
  class DeterministicDiscovery
    TOOL_NAMES = %w[catalog_search_tool search_passages].freeze
    SECOND_STAGE_DOCUMENT_LIMIT = 5

    # One tool call made during discovery and what it returned.
    #
    # passage_key is the key in the combined result that the call's passages go under, or nil for
    # a call that returns no passages.
    Search = Data.define(:name, :arguments, :passage_key, :result) do
      def same_call?(name, arguments)
        self.name == name && self.arguments == arguments
      end

      def error?
        result[:error]
      end

      def content
        result[:structured_content].to_h.deep_symbolize_keys
      end
    end

    def self.handles?(name)
      TOOL_NAMES.include?(name)
    end

    def initialize(tool_runner:)
      @tool_runner = tool_runner
    end

    def call(query:, requested_name:, requested_arguments:, context_filters: {})
      catalog_arguments = { "query" => query, "search_type" => "vector", "rows" => 10 }
      # This intercept replaces the model's plan, so carried filters stand in as a default when
      # the model asked for none of its own.
      filters = requested_arguments["filters"].presence if requested_name == "catalog_search_tool"
      filters ||= context_filters.presence
      catalog_arguments["filters"] = filters if filters.present?

      searches = [
        # Passages from the whole corpus are the least focused evidence, so they are kept apart and
        # sent after the catalog results' matched passages. Sent first, they can fill the tool
        # result on their own and push out the catalog passage that holds the answer.
        search("search_passages", { "query" => query }, passage_key: :broad_passages),
        search("catalog_search_tool", catalog_arguments)
      ]

      document_ids = second_stage_document_ids(searches.last)
      if document_ids.any?
        # Constrained passages are the most focused evidence. Put them first so the compactor's
        # per-type cap cannot discard them behind other passage results.
        searches.unshift(
          search("search_passages", { "query" => query, "document_ids" => document_ids }, passage_key: :passages)
        )
      end

      unless searches.any? { |made| made.same_call?(requested_name, requested_arguments) }
        searches << search(requested_name, requested_arguments, passage_key: :passages)
      end

      combine(searches)
    end

    private

    def search(name, arguments, passage_key: nil)
      Search.new(name:, arguments:, passage_key:, result: @tool_runner.call(name:, arguments:))
    end

    def second_stage_document_ids(catalog_search)
      return [] if catalog_search.error?

      Array(catalog_search.content[:results]).filter_map { |candidate| candidate.to_h.deep_symbolize_keys[:id].presence }
        .uniq
        .first(SECOND_STAGE_DOCUMENT_LIMIT)
    end

    def combine(searches)
      successful = searches.reject(&:error?)
      structured_content = { passages: [], results: [], broad_passages: [] }
      successful.each do |search|
        content = search.content
        structured_content[:results].concat(Array(content[:results]))
        structured_content[search.passage_key].concat(Array(content[:passages])) if search.passage_key
      end
      text = searches.map { |search| "#{search.name}:\n#{search.result[:text]}" }.join("\n\n")

      { text:, structured_content:, error: successful.empty? }
    end
  end
end
