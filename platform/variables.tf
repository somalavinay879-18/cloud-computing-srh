variable "project_id" {
  description = "Your GCP project ID"
  type        = string
}

variable "region" {
  description = "Your region"
  type        = string
  default     = "europe-west3"
}

variable "dataset_id" {
  description = "The BigQuery dataset from session 2"
  type        = string
  default     = "freight"
}

variable "raw_bucket" {
  description = "The raw bucket from session 1, like my-project-raw. Every ocean event is also kept here."
  type        = string
}

variable "alert_email" {
  description = "Where alerts and budget warnings go"
  type        = string
}

variable "alert_after_minutes" {
  description = "Alert when ocean events are this many minutes late. Below Nordic Home's 1-hour freshness target."
  type        = number
  default     = 45

  validation {
    condition     = var.alert_after_minutes >= 2 && var.alert_after_minutes < 60
    error_message = "Use 2 to 59 minutes: Pub/Sub reports once a minute, and the alert must fire before the 1-hour target is missed."
  }
}

variable "billing_account" {
  description = "Your billing account ID, like 01A2B3-C4D5E6-F7G8H9"
  type        = string
}

variable "monthly_budget" {
  description = "Nordic Home's monthly budget in US dollars"
  type        = number
  default     = 90
}
