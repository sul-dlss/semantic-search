# frozen_string_literal: true

module Chat
  # Pairs broad discovery with a passage search scoped to the best catalog candidates.
  class DeterministicDiscovery
    TOOL_NAMES = %w[catalog_search_tool search_passages].freeze
    SECOND_STAGE_DOCUMENT_LIMIT = 5

    def self.handles?(name)
      TOOL_NAMES.include?(name)
    end

    def initialize(tool_runner:)
      @tool_runner = tool_runner
    end

    def call(query:, requested_name:, requested_arguments:, context_filters: {})
      passage_search = [ "search_passages", { "query" => query } ]
      catalog_arguments = { "query" => query, "search_type" => "vector", "rows" => 10 }
      # This intercept replaces the model's plan, so carried filters stand in as a default when
      # the model asked for none of its own.
      filters = requested_arguments["filters"].presence if requested_name == "catalog_search_tool"
      filters ||= context_filters.presence
      catalog_arguments["filters"] = filters if filters.present?
      catalog_search = [ "catalog_search_tool", catalog_arguments ]
      passage_result = run(passage_search)
      catalog_result = run(catalog_search)
      # Passages from the whole corpus are the least focused evidence, so they are kept apart and
      # sent after the catalog results' matched passages. Sent first, they can fill the tool
      # result on their own and push out the catalog passage that holds the answer.
      results = [
        [ passage_search.first, passage_result, :broad_passages ],
        [ catalog_search.first, catalog_result, :passages ]
      ]

      document_ids = second_stage_document_ids(catalog_result)
      if document_ids.any?
        constrained_search = [ "search_passages", { "query" => query, "document_ids" => document_ids } ]
        # Constrained passages are the most focused evidence. Put them first so the compactor's
        # per-type cap cannot discard them behind other passage results.
        results.unshift([ constrained_search.first, run(constrained_search), :passages ])
      end

      requested_search = [ requested_name, requested_arguments ]
      unless [ passage_search, catalog_search ].include?(requested_search)
        results << [ requested_name, run(requested_search), :passages ]
      end

      combine(results)
    end

    private

    def run(search)
      name, arguments = search
      @tool_runner.call(name:, arguments:)
    end

    def second_stage_document_ids(result)
      return [] if result.blank? || result[:error]

      content = result[:structured_content].to_h.deep_symbolize_keys
      Array(content[:results]).filter_map { |candidate| candidate.to_h.deep_symbolize_keys[:id].presence }
        .uniq
        .first(SECOND_STAGE_DOCUMENT_LIMIT)
    end

    # @param searches [Array<Array(String, Hash, Symbol)>] each tool name, its result, and the key
    #   its passages are combined under
    def combine(searches)
      successful = searches.reject { |_name, result, _passage_key| result[:error] }
      structured_content = { passages: [], results: [], broad_passages: [] }
      successful.each do |_name, result, passage_key|
        result_content = result[:structured_content].to_h.deep_symbolize_keys
        structured_content[passage_key].concat(Array(result_content[:passages]))
        structured_content[:results].concat(Array(result_content[:results]))
      end
      text = searches.map do |name, result, _passage_key|
        "#{name}:\n#{result[:text]}"
      end.join("\n\n")

      { text:, structured_content:, error: successful.empty? }
    end
  end
end
