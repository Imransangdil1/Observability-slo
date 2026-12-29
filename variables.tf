variable "grafana_url" {
  description = "Grafana address, including the /grafana path."
  type        = string
  default     = "http://localhost:30080/grafana"
}

variable "grafana_auth" {
  description = "user:password or a service account token. Set it with TF_VAR_grafana_auth, never in a file."
  type        = string
  sensitive   = true
}

variable "prometheus_uid" {
  description = "UID of the Prometheus data source in Grafana."
  type        = string
  default     = "webstore-metrics"
}

variable "service" {
  description = "Service to protect, as it appears in the service_name label."
  type        = string
  default     = "checkout"
}

variable "slo_target" {
  description = "Share of requests that must succeed. 0.99 allows 1% to fail."
  type        = number
  default     = 0.995

  validation {
    condition     = var.slo_target > 0.5 && var.slo_target < 1
    error_message = "Use a fraction such as 0.99, not a percentage such as 99."
  }
}

variable "pagerduty_integration_key" {
  description = "Events API v2 key from a PagerDuty service. Set it with TF_VAR_pagerduty_integration_key. Empty means no paging."
  type        = string
  sensitive   = true
  default     = ""
}
