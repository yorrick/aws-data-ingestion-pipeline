resource "aws_ce_anomaly_monitor" "service_monitor" {
  name              = "service-monitor"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
}

resource "aws_ce_anomaly_subscription" "daily" {
  name = "daily"

  threshold_expression {
    or {
      dimension {
        key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
        match_options = [
          "GREATER_THAN_OR_EQUAL",
        ]
        values = [
          "5",
        ]
      }
    }
    or {
      dimension {
        key           = "ANOMALY_TOTAL_IMPACT_PERCENTAGE"
        match_options = [
          "GREATER_THAN_OR_EQUAL",
        ]
        values = [
          "30",
        ]
      }
    }
  }

  frequency = "DAILY"

  monitor_arn_list = [
    aws_ce_anomaly_monitor.service_monitor.arn,
  ]

  subscriber {
    type    = "EMAIL"
    address = "hydra-insights-ops@phxlabs.ca"
  }
}

resource "aws_ce_cost_allocation_tag" "allowed_tags" {
  for_each = toset(var.cost_explorer_enabled_tags)
  tag_key  = each.key
  status  = "Active"
}
