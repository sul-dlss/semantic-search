# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Copying a chat response", type: :system do
  let(:source_url) { "http://www.example.com/catalog/qc927xz9938" }
  let(:answer) do
    "Students grew weary ([The Stanford observer, p. 294](#{source_url})). " \
      "See also [the band](https://band.stanford.edu)."
  end
  let(:events) do
    [
      [ "sources", { sources: [ { title: "The Stanford observer", url: source_url, pages: [ 294 ],
                                  page_files: { "294" => "observer.pdf" } } ] } ],
      [ "delta", { content: answer } ],
      [ "done", {} ]
    ].map { |event, data| "event: #{event}\ndata: #{JSON.generate(data)}\n\n" }
  end

  before do
    driven_by :selenium, using: :headless_chrome
    allow(Chat::Conversation).to receive(:new).and_return(instance_double(Chat::Conversation, each_event: events.each))
  end

  it "keeps the cited page in the plain text links" do
    visit chat_path
    fill_in "message", with: "What did students say about the band?"
    find("[data-chat-target='submit']").click
    expect(page).to have_link("The Stanford observer, p. 294")

    page.execute_script(<<~JS)
      window.copiedItems = []
      navigator.clipboard.write = async (items) => { window.copiedItems = items }
    JS
    click_on "Copy response"
    expect(page).to have_text("Copied")

    plain_text = page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      window.copiedItems[0].getType("text/plain").then((blob) => blob.text()).then(done)
    JS
    expect(plain_text).to eq(
      "Students grew weary ([The Stanford observer, p. 294](#{source_url}?filename=observer.pdf&page=294)). " \
      "See also [the band](https://band.stanford.edu)."
    )
  end
end
