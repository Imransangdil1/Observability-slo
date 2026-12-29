locals {
  # Only whether a key exists is revealed here, never the key itself.
  paging_enabled = nonsensitive(var.pagerduty_integration_key != "")
}

resource "grafana_contact_point" "pagerduty" {
  count = local.paging_enabled ? 1 : 0
  name  = "PagerDuty - ${var.service}"

  pagerduty {
    integration_key = var.pagerduty_integration_key

    # The fast alert arrives as critical and the slow one as warning.
    severity  = "{{ .CommonLabels.severity }}"
    summary   = "{{ .CommonAnnotations.summary }}"
    component = var.service
    source    = "grafana"
  }

  # When paging is switched off, detach the alerts before deleting this.
  lifecycle {
    create_before_destroy = true
  }
}
