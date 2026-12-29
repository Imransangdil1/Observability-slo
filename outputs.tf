output "dashboard" {
  description = "Path of the dashboard on your Grafana address."
  value       = "/grafana/d/${grafana_dashboard.slo.uid}"
}

output "error_budget_percent" {
  value = local.budget_percent
}

output "burn_rate_query" {
  description = "Paste into Grafana Explore to check the number by hand."
  value       = local.burn["1h"]
}

output "paging" {
  value = local.paging_enabled ? "PagerDuty" : "off (set TF_VAR_pagerduty_integration_key)"
}
