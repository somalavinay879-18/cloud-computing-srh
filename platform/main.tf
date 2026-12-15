# My design for SHP02 Nordic Home, built (docs/architecture/nordic-home.md).
# Ocean events: Pub/Sub -> BigQuery subscription -> a clean view -> ops view.
# No Kafka, no Dataflow, no Dataproc: nothing here runs, or bills, by the hour.

data "google_project" "this" {}

locals {
  # Pub/Sub's own service agent writes to BigQuery and Cloud Storage for us.
  pubsub_agent = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
  seven_days   = "604800s"
  labels = {
    course   = "cloud-computing-srh"
    customer = "shp02-nordic-home"
  }
}

resource "google_project_service" "services" {
  for_each = toset([
    "pubsub.googleapis.com",
    "bigquery.googleapis.com",
    "storage.googleapis.com",
    "monitoring.googleapis.com",
    "billingbudgets.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}

# ---------------------------------------------------------------- topics

# Carrier feeds publish ocean events here. 7 days of retention lets us replay.
resource "google_pubsub_topic" "ocean_events" {
  name                       = "ocean-events"
  message_retention_duration = local.seven_days
  labels                     = local.labels
  depends_on                 = [google_project_service.services]
}

# Events BigQuery can't take go here, so none are lost.
resource "google_pubsub_topic" "dead_letter" {
  name       = "ocean-events-dead-letter"
  labels     = local.labels
  depends_on = [google_project_service.services]
}

resource "google_pubsub_subscription" "dead_letter_debug" {
  name  = "ocean-events-dead-letter-debug"
  topic = google_pubsub_topic.dead_letter.id

  expiration_policy {
    ttl = ""
  }

  labels = local.labels
}

# ------------------------------------------------------------ live path

# Raw ocean events, exactly as Pub/Sub delivers them.
resource "google_bigquery_table" "ocean_events_raw" {
  dataset_id          = var.dataset_id
  table_id            = "ocean_events_raw"
  deletion_protection = false
  description         = "Ocean shipment events, written by the ocean-events-to-bigquery subscription"

  time_partitioning {
    type  = "DAY"
    field = "publish_time"
  }

  schema = jsonencode([
    { name = "subscription_name", type = "STRING" },
    { name = "message_id", type = "STRING" },
    { name = "publish_time", type = "TIMESTAMP" },
    { name = "attributes", type = "JSON" },
    { name = "data", type = "JSON" },
  ])

  labels = local.labels
}

# Pub/Sub writes every event straight into BigQuery, within seconds.
resource "google_pubsub_subscription" "to_bigquery" {
  name  = "ocean-events-to-bigquery"
  topic = google_pubsub_topic.ocean_events.id

  bigquery_config {
    table          = "${google_bigquery_table.ocean_events_raw.project}.${google_bigquery_table.ocean_events_raw.dataset_id}.${google_bigquery_table.ocean_events_raw.table_id}"
    write_metadata = true
  }

  dead_letter_policy {
    dead_letter_topic     = google_pubsub_topic.dead_letter.id
    max_delivery_attempts = 5
  }

  expiration_policy {
    ttl = ""
  }

  labels     = local.labels
  depends_on = [google_bigquery_table_iam_member.pubsub_writes_table]
}

# A second subscription keeps every event in the raw bucket, so any table can
# be rebuilt later. Files close every 5 minutes.
resource "google_pubsub_subscription" "to_archive" {
  name  = "ocean-events-to-archive"
  topic = google_pubsub_topic.ocean_events.id

  cloud_storage_config {
    bucket          = var.raw_bucket
    filename_prefix = "ocean-events/"
    filename_suffix = ".json"
    max_duration    = "300s"
  }

  expiration_policy {
    ttl = ""
  }

  labels     = local.labels
  depends_on = [google_storage_bucket_iam_member.pubsub_writes_archive, google_storage_bucket_iam_member.pubsub_reads_bucket]
}

# ---------------------------------------------------------- clean data

# One row per event: duplicates removed on event_id, and the partner feed's
# other field names (carrier_code, occurred_at) mapped to ours.
resource "google_bigquery_table" "ocean_events_clean" {
  dataset_id          = var.dataset_id
  table_id            = "ocean_events_clean"
  deletion_protection = false
  description         = "Ocean events, one row per event_id"

  view {
    query          = templatefile("${path.module}/sql/ocean_events_clean.sql", { dataset = var.dataset_id })
    use_legacy_sql = false
  }

  labels     = local.labels
  depends_on = [google_bigquery_table.ocean_events_raw]
}

# How old the newest ocean event is: the freshness number, in one row.
resource "google_bigquery_table" "freshness" {
  dataset_id          = var.dataset_id
  table_id            = "ocean_freshness"
  deletion_protection = false
  description         = "Minutes since the newest ocean event reached BigQuery"

  view {
    query          = templatefile("${path.module}/sql/freshness.sql", { dataset = var.dataset_id })
    use_legacy_sql = false
  }

  labels     = local.labels
  depends_on = [google_bigquery_table.ocean_events_raw]
}

# ------------------------------------------------------------------- IAM

resource "google_bigquery_table_iam_member" "pubsub_writes_table" {
  project    = google_bigquery_table.ocean_events_raw.project
  dataset_id = google_bigquery_table.ocean_events_raw.dataset_id
  table_id   = google_bigquery_table.ocean_events_raw.table_id
  role       = "roles/bigquery.dataEditor"
  member     = local.pubsub_agent
  depends_on = [google_project_service.services]
}

resource "google_storage_bucket_iam_member" "pubsub_writes_archive" {
  bucket = var.raw_bucket
  role   = "roles/storage.objectCreator"
  member = local.pubsub_agent
}

resource "google_storage_bucket_iam_member" "pubsub_reads_bucket" {
  bucket = var.raw_bucket
  role   = "roles/storage.legacyBucketReader"
  member = local.pubsub_agent
}

resource "google_pubsub_topic_iam_member" "pubsub_publishes_dead_letters" {
  topic  = google_pubsub_topic.dead_letter.name
  role   = "roles/pubsub.publisher"
  member = local.pubsub_agent
}

resource "google_pubsub_subscription_iam_member" "pubsub_forwards_dead_letters" {
  subscription = google_pubsub_subscription.to_bigquery.name
  role         = "roles/pubsub.subscriber"
  member       = local.pubsub_agent
}

# ---------------------------------------------------------------- alerts

resource "google_monitoring_notification_channel" "email" {
  display_name = "Nordic Home platform: email"
  type         = "email"
  labels = {
    email_address = var.alert_email
  }
  user_labels = local.labels
  depends_on  = [google_project_service.services]
}

# Alert 1: events arrive, but BigQuery isn't taking them, so they wait.
resource "google_monitoring_alert_policy" "ocean_backlog" {
  display_name = "Nordic Home: ocean events are waiting"
  combiner     = "OR"

  conditions {
    display_name = "Oldest unread ocean event is older than ${var.alert_after_minutes} min"

    condition_threshold {
      filter          = "resource.type = \"pubsub_subscription\" AND resource.labels.subscription_id = \"${google_pubsub_subscription.to_bigquery.name}\" AND metric.type = \"pubsub.googleapis.com/subscription/oldest_unacked_message_age\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.alert_after_minutes * 60
      duration        = "60s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MAX"
      }

      trigger {
        count = 1
      }
    }
  }

  documentation {
    mime_type = "text/markdown"
    content   = <<-EOT
      Ocean events are arriving but BigQuery isn't taking them, so Nordic Home's ops view is going stale.
      Steps: docs/runbooks/freshness-alert.md, section "Ocean path".
    EOT
  }

  alert_strategy {
    auto_close = "1800s"
  }

  notification_channels = [google_monitoring_notification_channel.email.id]
  user_labels           = local.labels
}

# Alert 2: nothing arrives at all. Alert 1 can't see this: with no messages
# there is no backlog to grow old.
resource "google_monitoring_alert_policy" "ocean_silent" {
  display_name = "Nordic Home: no ocean events arriving"
  combiner     = "OR"

  conditions {
    display_name = "No ocean events published for ${var.alert_after_minutes} min"

    condition_absent {
      filter   = "resource.type = \"pubsub_topic\" AND resource.labels.topic_id = \"${google_pubsub_topic.ocean_events.name}\" AND metric.type = \"pubsub.googleapis.com/topic/send_message_operation_count\""
      duration = "${var.alert_after_minutes * 60}s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_SUM"
      }

      trigger {
        count = 1
      }
    }
  }

  documentation {
    mime_type = "text/markdown"
    content   = <<-EOT
      No ocean events have reached Pub/Sub, so Nordic Home's ops view is going stale.
      Steps: docs/runbooks/freshness-alert.md, section "Ocean path".
    EOT
  }

  alert_strategy {
    auto_close = "1800s"
  }

  notification_channels = [google_monitoring_notification_channel.email.id]
  user_labels           = local.labels
}

# ------------------------------------------------------------------ budget

# Emails at 50% and 90% of Nordic Home's budget, and when the forecast passes
# 100%. Credits are left out, so it shows what the platform really costs.
resource "google_billing_budget" "nordic_home" {
  billing_account = var.billing_account
  display_name    = "Nordic Home platform"

  budget_filter {
    projects               = ["projects/${data.google_project.this.number}"]
    credit_types_treatment = "EXCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      units = tostring(var.monthly_budget)
    }
  }

  threshold_rules {
    threshold_percent = 0.5
  }
  threshold_rules {
    threshold_percent = 0.9
  }
  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }

  all_updates_rule {
    monitoring_notification_channels = [google_monitoring_notification_channel.email.id]
  }

  depends_on = [google_project_service.services]
}
