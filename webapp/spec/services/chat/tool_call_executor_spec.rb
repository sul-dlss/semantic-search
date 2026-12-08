# frozen_string_literal: true

require "rails_helper"

RSpec.describe Chat::ToolCallExecutor do
  let(:tool_runner) { instance_double(Chat::ToolRunner, definitions: [ { type: "function" } ]) }
  let(:source_collection) { instance_double(Chat::SourceCollection, add: nil) }
  let(:result_compactor) { instance_double(Chat::ToolResultCompactor, call: "compacted result") }
  let(:executor) do
    described_class.new(
      tool_runner:,
      source_collection:,
      question: "Which frog?",
      result_compactor:
    )
  end

  def tool_call(id, name: "catalog_search_tool", arguments: { query: "frog" }.to_json)
    {
      "id" => id,
      "function" => { "name" => name, "arguments" => arguments }
    }
  end

  before do
    allow(Rails.configuration.x.chat).to receive(:max_tool_calls).and_return(10)
  end

  it "pairs the first discovery request with passage and vector searches" do
    passage_result = { text: "Passage", structured_content: { passages: [ { document_id: "abc" } ] } }
    catalog_result = { text: "Catalog", structured_content: { results: [ { title: "Frogs" } ] } }
    requested_result = { text: "Requested", structured_content: { results: [ { title: "Toads" } ] } }
    allow(tool_runner).to receive(:call).and_return(passage_result, catalog_result, requested_result)

    messages = executor.execute([ tool_call("call-1", arguments: { query: "amphibians" }.to_json) ]) { }

    expect(tool_runner).to have_received(:call).with(
      name: "search_passages",
      arguments: { "query" => "Which frog?" }
    ).ordered
    expect(tool_runner).to have_received(:call).with(
      name: "catalog_search_tool",
      arguments: { "query" => "Which frog?", "search_type" => "vector", "rows" => 10 }
    ).ordered
    expect(tool_runner).to have_received(:call).with(
      name: "catalog_search_tool",
      arguments: { "query" => "amphibians" }
    ).ordered
    expect(source_collection).to have_received(:add).with(
      passages: [],
      results: [ { title: "Frogs" }, { title: "Toads" } ],
      broad_passages: [ { document_id: "abc" } ]
    )
    expect(messages.first).to include(
      "role" => "tool",
      "tool_call_id" => "call-1",
      "content" => "compacted result"
    )
  end

  it "uses the requested research query for a directive and carries its collection filter into catalog discovery" do
    directive = "Please limit your response to Stanford Oral History collections. " \
                "Please list passages where people talk about auditioning for the band."
    executor = described_class.new(tool_runner:, source_collection:, question: directive, result_compactor:)
    allow(tool_runner).to receive(:call).and_return(text: "No results", structured_content: {})
    query = "People talking about auditioning for the band"
    arguments = { query:, search_type: "vector", filters: { collection: "Stanford Oral History" } }

    executor.execute([ tool_call("call-1", arguments: arguments.to_json) ]) { }

    expect(tool_runner).to have_received(:call).with(
      name: "search_passages", arguments: { "query" => query }
    )
    expect(tool_runner).to have_received(:call).with(
      name: "catalog_search_tool",
      arguments: { "query" => query, "search_type" => "vector", "rows" => 10,
                   "filters" => { "collection" => "Stanford Oral History" } }
    )
  end

  it "uses the research query when a directive contains a question" do
    executor = described_class.new(
      tool_runner:, source_collection:,
      question: "Please limit your response to Stanford Oral History. Where do people discuss band auditions?",
      result_compactor:
    )
    allow(tool_runner).to receive(:call).and_return(text: "No results", structured_content: {})

    executor.execute([ tool_call("call-1", arguments: { query: "Where do people discuss band auditions?" }.to_json) ]) { }

    expect(tool_runner).to have_received(:call).with(
      name: "search_passages", arguments: { "query" => "Where do people discuss band auditions?" }
    )
  end

  it "uses the research query for a question about a carried search" do
    executor = described_class.new(
      tool_runner:, source_collection:,
      question: "Is there anything about this topic outside the collection I filtered to?",
      result_compactor:, search_context: true
    )
    allow(tool_runner).to receive(:call).and_return(text: "No results", structured_content: {})

    executor.execute([ tool_call("call-1", arguments: { query: "oral history interview" }.to_json) ]) { }

    expect(tool_runner).to have_received(:call).with(
      name: "search_passages", arguments: { "query" => "oral history interview" }
    )
    expect(tool_runner).not_to have_received(:call).with(
      name: "search_passages", arguments: { "query" => "Is there anything about this topic outside the collection I filtered to?" }
    )
  end

  it "returns a tool response for every call when the execution limit is reached" do
    allow(Rails.configuration.x.chat).to receive(:max_tool_calls).and_return(1)
    allow(tool_runner).to receive(:call).and_return(text: "Result", structured_content: {})

    messages = executor.execute([ tool_call("call-1"), tool_call("call-2") ]) { }

    expect(messages.length).to eq(2)
    expect(messages.last).to include(
      "tool_call_id" => "call-2",
      "content" => "The tool-call limit has been reached. Use the evidence already returned."
    )
    expect(executor).to be_limit_reached
  end

  it "emits each requested call with the arguments and result given to the agent" do
    allow(Rails.configuration.x.chat).to receive(:max_tool_calls).and_return(1)
    allow(tool_runner).to receive(:call).with(name: "get_document_chunks", arguments: { "query" => "frog" }).and_return(
      text: "Passage found", structured_content: {}
    )
    calls = [ tool_call("call-1", name: "get_document_chunks"), tool_call("call-2", name: "get_document_chunks") ]
    events = []

    executor.execute(calls) { |event, data| events << [ event, data ] }

    expect(events.select { |event, _| event == "status" }).to eq([
      [ "status", { message: "Searching the collections…" } ]
    ])
    expect(events.select { |event, _| event == "tool_call" }).to eq([
      [ "tool_call", { id: "call-1", name: "get_document_chunks", arguments: '{"query":"frog"}', result: "compacted result" } ],
      [ "tool_call", { id: "call-2", name: "get_document_chunks", arguments: '{"query":"frog"}',
                       result: "The tool-call limit has been reached. Use the evidence already returned." } ]
    ])
  end
end
