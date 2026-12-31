# frozen_string_literal: true

require "rails_helper"

RSpec.describe "solr request instrumentation" do
  def instrument(error: nil)
    ActiveSupport::Notifications.instrument("solr_request.blacklight", path: "select") do |payload|
      raise error if error

      payload[:response] = { "responseHeader" => { "QTime" => 12 } }
    end
  end

  it "logs each request" do
    allow(Rails.logger).to receive(:info)

    instrument

    expect(Rails.logger).to have_received(:info) do |message|
      expect(JSON.parse(message)).to include("event" => "solr_request.blacklight", "outcome" => "success",
                                             "path" => "select", "qtime_ms" => 12)
    end
  end

  it "logs a failed request" do
    allow(Rails.logger).to receive(:warn)

    expect { instrument(error: RuntimeError) }.to raise_error(RuntimeError)

    expect(Rails.logger).to have_received(:warn) do |message|
      expect(JSON.parse(message)).to include("outcome" => "error", "error_class" => "RuntimeError")
    end
  end
end
