# frozen_string_literal: true

# Searchlight logs its other requests, but only records Solr's timing for the results page.
ActiveSupport::Notifications.subscribe("solr_request.blacklight") do |event|
  error_class = event.payload[:exception]&.first

  Rails.logger.public_send(
    error_class ? :warn : :info,
    {
      event: event.name,
      outcome: error_class ? "error" : "success",
      path: event.payload[:path],
      duration_ms: event.duration.round(1),
      qtime_ms: event.payload[:response]&.dig("responseHeader", "QTime"),
      error_class: error_class
    }.compact.to_json
  )
end
