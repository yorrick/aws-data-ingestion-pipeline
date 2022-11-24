module "dev_incident_topic" {
  source     = "../modules/sns-alarm-topic"
  topic_name = "dev_incident_topic"
}

module "prod_incident_topic" {
  source     = "../modules/sns-alarm-topic"
  topic_name = "prod_incident_topic"
}
