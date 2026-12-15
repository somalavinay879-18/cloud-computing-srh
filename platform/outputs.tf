output "topic" {
  description = "Publish ocean events here"
  value       = google_pubsub_topic.ocean_events.id
}

output "raw_table" {
  description = "Raw ocean events, as Pub/Sub delivers them"
  value       = "${var.project_id}.${var.dataset_id}.${google_bigquery_table.ocean_events_raw.table_id}"
}

output "clean_view" {
  description = "One row per event, for the ops view"
  value       = "${var.project_id}.${var.dataset_id}.${google_bigquery_table.ocean_events_clean.table_id}"
}

output "check_freshness" {
  description = "Run this to see how far behind the data is"
  value       = "bq query --use_legacy_sql=false 'SELECT * FROM ${var.dataset_id}.${google_bigquery_table.freshness.table_id}'"
}
