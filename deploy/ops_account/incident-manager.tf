module "test_response_plan" {
  source = "../modules/adhoc-terraform-resource"

  create_command = "./../../incident_manager.py create-response-plan"
  destroy_command = "./../../incident_manager.py destroy-response-plan"

  triggers = {
    name = "test_response_plan"
    summary-file = abspath("./response_plans/test_response_plan.md")
#    summary = "some summary 4"
    chatbot-topic-arn = module.dev_incident_topic.topic_arn
    engagement-plan-arn = local.default_escalation_plan_arn
  }
}

data "external" "test_response_plan_arn" {
  program = ["./../incident_manager.py", "get-response-plan-arn"]

  query = {
    name = "test_response_plan"
  }

  depends_on = [module.test_response_plan]
}

output "test_response_plan_arn" {
  value = data.external.test_response_plan_arn.result
}