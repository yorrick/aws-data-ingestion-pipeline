
resource "aws_cloudformation_stack" "incident_manager" {
  name = "incident-manager"
  template_body = "${file("cloudformation-templates/incident-manager.yml")}"
}
