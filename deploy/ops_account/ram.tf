resource "aws_ram_resource_share" "incident_manager_resource_share" {
  name                      = "incident_manager_resource_share"
  allow_external_principals = true
}

resource "aws_ram_resource_association" "incident_manager_escalation_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
#  resource_arn       = aws_subnet.example.arn
}

resource "aws_ram_resource_association" "incident_manager_response_plan" {
  resource_share_arn = aws_ram_resource_share.incident_manager_resource_share.arn
#  resource_arn       = aws_subnet.example.arn
}
