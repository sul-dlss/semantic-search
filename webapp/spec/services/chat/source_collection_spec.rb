# frozen_string_literal: true

require "rails_helper"

RSpec.describe Chat::SourceCollection do
  subject(:collection) { described_class.new }

  before do
    allow(Rails.configuration.x.chat).to receive(:max_sources).and_return(10)
    allow(Rails.configuration.x.chat).to receive(:max_source_event_characters).and_return(64_000)
  end

  it "collects sources and merges pages for duplicate URLs" do
    collection.add(
      results: [
        {
          title: "Frog papers",
          url: "http://example.test/frogs",
          matched_chunks: [ { pages: [ 2 ] } ]
        }
      ],
      passages: [
        {
          document_title: "Frog papers",
          url: "http://example.test/frogs",
          pages: [ 4 ]
        }
      ]
    )

    selection = collection.for_answer("Frog papers contains the answer.")

    expect(selection.sources).to eq(
      [ { title: "Frog papers", url: "http://example.test/frogs", pages: [ "2", "4" ] } ]
    )
    expect(selection).not_to be_truncated
  end

  it "records the file each page came from so a citation can open it, keeping the first file for a page" do
    collection.add(
      results: [
        {
          title: "Kurland oral history",
          url: "http://example.test/kurland",
          matched_chunks: [ { filename: "transcript.pdf", pages: [ 14 ] }, { filename: "_metadata_" } ]
        }
      ]
    )
    collection.add(
      passages: [
        { document_title: "Kurland oral history", url: "http://example.test/kurland", filename: "notes.pdf", pages: [ 14 ] },
        { document_title: "Kurland oral history", url: "http://example.test/kurland", filename: "notes.pdf", pages: [ 2 ] }
      ]
    )

    expect(collection.for_answer("Kurland oral history says so.").sources).to eq(
      [
        {
          title: "Kurland oral history",
          url: "http://example.test/kurland",
          pages: [ "14", "2" ],
          page_files: { "14" => "transcript.pdf", "2" => "notes.pdf" }
        }
      ]
    )
  end

  it "does not make a source of a result found without any matching chunks" do
    collection.add(results: [ { title: "Restricted record", url: "http://example.test/restricted" } ])

    expect(collection.for_answer("Restricted record says so.").sources).to be_empty
  end

  it "makes sources of corpus-wide passages" do
    collection.add(broad_passages: [ { document_title: "Frog papers", url: "http://example.test/frogs", pages: [ 4 ] } ])

    expect(collection.for_answer("Frog papers says so.").sources).to eq(
      [ { title: "Frog papers", url: "http://example.test/frogs", pages: [ "4" ] } ]
    )
  end

  it "makes a source of a result once a passage from it is retrieved" do
    collection.add(results: [ { title: "Frog papers", url: "http://example.test/frogs" } ])
    collection.add(passages: [ { document_title: "Frog papers", url: "http://example.test/frogs", pages: [ 4 ] } ])

    expect(collection.for_answer("Frog papers says so.").sources).to eq(
      [ { title: "Frog papers", url: "http://example.test/frogs", pages: [ "4" ] } ]
    )
  end

  describe "#seed" do
    let(:carried) { { title: "Carried record", url: "http://example.test/carried" } }

    it "makes a carried document citable so its link is not unwrapped as unverified" do
      collection.seed(results: [ carried ])

      expect(collection.for_answer("Carried record is relevant.").sources).to eq([ carried ])
    end

    it "keeps an uncited carried document out of the source list shown to the user" do
      collection.seed(results: [ carried ])
      collection.add(results: [ { title: "Retrieved record", url: "http://example.test/retrieved", matched_chunks: [ { text: "Evidence." } ] } ])

      selection = collection.for_answer("Retrieved record answers the question.")

      expect(selection.sources.map { |source| source[:title] }).to eq([ "Retrieved record" ])
    end

    it "does not let carried documents crowd retrieved evidence out of the floor" do
      collection.seed(results: 20.times.map { |i| { title: "Carried #{i}", url: "http://example.test/c#{i}" } })
      collection.add(results: [ { title: "Retrieved record", url: "http://example.test/retrieved", matched_chunks: [ { text: "Evidence." } ] } ])

      selection = collection.for_answer("An answer that cites nothing by name.")

      expect(selection.sources.map { |source| source[:title] }).to eq([ "Retrieved record" ])
    end

    it "promotes a carried document to retrieved once a tool returns it, without duplicating it" do
      collection.seed(results: [ carried ])
      collection.add(results: [ carried.merge(matched_chunks: [ { pages: [ 7 ] } ]) ])

      selection = collection.for_answer("An answer that cites nothing by name.")

      expect(selection.sources).to eq([ carried.merge(pages: [ "7" ]) ])
    end
  end

  it "prioritizes a cited source and reports presentation truncation" do
    allow(Rails.configuration.x.chat).to receive(:max_sources).and_return(1)
    sources = 11.times.map do |index|
      { title: format("Source %02d", index + 1), url: "http://example.test/#{index + 1}" }
    end
    collection.add(results: sources.map { |source| source.merge(matched_chunks: [ { text: "Evidence." } ]) })

    selection = collection.for_answer("The answer appears in Source 11.")

    expect(selection.sources.first).to eq(sources.last)
    expect(selection.emitted_sources).to eq([ sources.last ])
    expect(selection).to be_truncated
  end
end
