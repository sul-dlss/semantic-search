# frozen_string_literal: true

require "rails_helper"

# Searchlight asks ChunkPolicy who may read restricted chunks; these cover its connection to our login.
RSpec.describe "Restricted chunks", type: :request do
  describe "matching excerpts" do
    let(:documents) do
      Blacklight::Solr::Response.new(
        { "response" => { "numFound" => 1, "start" => 0, "docs" => [ { "id" => "bb191qg8085", "doc_type_ssi" => "parent" } ] } },
        {}, blacklight_config: CatalogController.blacklight_config, document_model: SolrDocument
      )
    end
    let(:excerpts) do
      { "bb191qg8085" => [ { chunk_id: "bb191qg8085_thesis_pdf_c2", snippet: "secret <mark>water</mark> rights", public: false } ] }
    end
    let(:results_url) { "http://www.example.com/catalog?q=Water+Rights" }

    before do
      allow_any_instance_of(Blacklight::Solr::Repository).to receive(:search).and_return(documents)
      allow(Searchlight::MatchingExcerpts).to receive(:new)
        .and_return(instance_double(Searchlight::MatchingExcerpts, call: excerpts))
    end

    def get_excerpts
      # Title-like queries classify as keyword searches, which keeps LiteLLM out of the request.
      get matching_excerpts_path(q: "Water Rights", ids: %w[bb191qg8085]), headers: { "Referer" => results_url }
    end

    it "offers an anonymous user a login that returns to the results" do
      get_excerpts

      link = Nokogiri::HTML.fragment(response.body).at_css(".matching-excerpts-restricted a")
      expect(link["href"]).to eq(login_path(return_to: results_url))
      expect(response.body).not_to include("secret")
    end

    it "shows them to a logged in user" do
      sign_in
      get_excerpts

      expect(response.body).to include("secret")
    end
  end

  describe "MCP tools" do
    let(:solr_requests) { [] }

    before do
      # sign_in and the request have to share a host to share the session
      host! "localhost"
      allow_any_instance_of(Blacklight::Solr::Repository).to receive(:search) do |_repository, params:|
        solr_requests << params.to_json
        Blacklight::Solr::Response.new({ "response" => { "numFound" => 0, "start" => 0, "docs" => [] } }, {},
                                       blacklight_config: CatalogController.blacklight_config, document_model: SolrDocument)
      end
    end

    def read_chunks
      post "/mcp",
           params: {
             jsonrpc: "2.0", id: "1", method: "tools/call",
             params: {
               name: "get_document_chunks",
               arguments: { document_id: "abc123" },
               _meta: {
                 "io.modelcontextprotocol/protocolVersion": "2026-07-28",
                 "io.modelcontextprotocol/clientInfo": { name: "semantic-search-spec", version: "1.0.0" },
                 "io.modelcontextprotocol/clientCapabilities": {}
               }
             }
           }.to_json,
           headers: {
             "Content-Type" => "application/json",
             "Accept" => "application/json, text/event-stream",
             "Host" => "localhost",
             "MCP-Protocol-Version" => "2026-07-28",
             "Mcp-Method" => "tools/call",
             "Mcp-Name" => "get_document_chunks"
           }
    end

    it "limits anonymous users to public chunks" do
      read_chunks

      expect(solr_requests).to include(a_string_including("public_bsi:true"))
    end

    it "lets logged in users read every chunk" do
      sign_in
      read_chunks

      expect(solr_requests).not_to be_empty
      expect(solr_requests).not_to include(a_string_including("public_bsi"))
    end
  end
end
