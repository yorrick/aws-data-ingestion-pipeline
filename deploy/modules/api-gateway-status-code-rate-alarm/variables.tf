variable "alarm_name" {
  description = "Name of the alarm"
  type = string
}

variable "alarm_description" {
  description = "Description of the alarm"
  type = string
}

variable "alarm_prefix" {
  description = "Prefix of the alarm"
  type = string
}

variable "http_status" {
  description = "HTTP status code to monitor"
  type = number
}

variable "allowed_rate" {
  description = "Allowed rate of errors per period"
  type = number
}

variable "min_sample_size" {
  description = "If sum of queries is below that value during the monitoring period, we do not consider rate"
  type = number
  default = 0
}

variable "period" {
  description = "Period in seconds over which the number of errors is evaluated"
  type = number
}

variable "evaluation_periods" {
  description = "Number of periods over which data is compared to the specified threshold"
  type = number
  default = 1
}

variable "total_metric_name" {
  description = "Name of the total metric"
  type = string
}

variable "log_group_name" {
  description = "Name of the log group"
  type = string
}

variable "response_plan_arns" {
  description = "ARN of the response plan to associate with the alarm"
  type = list(string)
  default = []
}

variable "tags" {
  description = "A mapping of tags to assign to the resource"
  type = map(string)
  default = {}
}

