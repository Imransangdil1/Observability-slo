locals {
  # 1 - 0.99 is not exactly 0.01 in floating point, so round it.
  error_budget   = tonumber(format("%.6f", 1 - var.slo_target))
  budget_percent = tonumber(format("%.4f", local.error_budget * 100))

  selector = "service_name=\"${var.service}\", span_kind=\"SPAN_KIND_SERVER\""

  # One burn-rate query per time window, shared by the alerts and the dashboard.
  windows = ["5m", "30m", "1h", "6h", "$__range"]
  burn = {
    for w in local.windows : w => <<-EOT
      (
        sum(rate(traces_span_metrics_calls_total{${local.selector}, status_code="STATUS_CODE_ERROR"}[${w}]))
        / (sum(rate(traces_span_metrics_calls_total{${local.selector}}[${w}])) > 0)
        / ${local.error_budget}
      ) or vector(0)
    EOT
  }

  window_seconds = { "5m" = 300, "30m" = 1800, "1h" = 3600, "6h" = 21600 }

  # The long window proves it is serious. The short one proves it is still happening.
  alerts = [
    {
      name     = "fast"
      long     = "1h"
      short    = "5m"
      factor   = 14.4
      severity = "critical"
      meaning  = "At 14.4x, 2% of a 30-day budget goes in one hour."
    },
    {
      name     = "slow"
      long     = "6h"
      short    = "30m"
      factor   = 6
      severity = "warning"
      meaning  = "At 6x, 5% of a 30-day budget goes in six hours."
    },
  ]
}

resource "grafana_folder" "slo" {
  uid   = "slo-as-code"
  title = "SLO as code"
}

resource "grafana_dashboard" "slo" {
  folder    = grafana_folder.slo.uid
  overwrite = true

  config_json = templatefile("${path.module}/dashboard.json.tftpl", {
    service        = var.service
    selector       = local.selector
    error_budget   = local.error_budget
    budget_percent = local.budget_percent
    prometheus_uid = var.prometheus_uid
    burn           = local.burn
  })
}

resource "grafana_rule_group" "burn_rate" {
  name             = "${var.service}-slo"
  folder_uid       = grafana_folder.slo.uid
  interval_seconds = 60

  dynamic "rule" {
    for_each = local.alerts

    content {
      name           = "${var.service} burn rate - ${rule.value.name}"
      condition      = "C"
      for            = "0s"
      no_data_state  = "NoData"
      exec_err_state = "Error"

      labels = {
        service_name = var.service
        severity     = rule.value.severity
        slo          = "${var.service}-availability"
      }

      annotations = {
        summary          = "${var.service} is burning its error budget more than ${rule.value.factor}x too fast"
        description      = "Burn rate over ${rule.value.long}: {{ printf \"%.1f\" $values.A.Value }}x. Over ${rule.value.short}: {{ printf \"%.1f\" $values.B.Value }}x. ${rule.value.meaning}"
        __dashboardUid__ = grafana_dashboard.slo.uid
        __panelId__      = "5"
      }

      # Send straight to PagerDuty. This leaves Grafana's other alert routing untouched.
      dynamic "notification_settings" {
        for_each = grafana_contact_point.pagerduty

        content {
          contact_point = notification_settings.value.name
        }
      }

      # A = long window, B = short window
      dynamic "data" {
        for_each = { A = rule.value.long, B = rule.value.short }

        content {
          ref_id         = data.key
          datasource_uid = var.prometheus_uid

          relative_time_range {
            from = local.window_seconds[data.value]
            to   = 0
          }

          model = jsonencode({
            refId   = data.key
            expr    = local.burn[data.value]
            instant = true
            range   = false
          })
        }
      }

      # C = the condition: both windows must be over the limit
      data {
        ref_id         = "C"
        datasource_uid = "__expr__"

        relative_time_range {
          from = 0
          to   = 0
        }

        model = jsonencode({
          refId      = "C"
          type       = "math"
          expression = "$A > ${rule.value.factor} && $B > ${rule.value.factor}"
          datasource = { type = "__expr__", uid = "__expr__" }
        })
      }
    }
  }
}
