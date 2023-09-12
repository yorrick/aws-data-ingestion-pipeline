## Principles

Resource tagging is mainly used in cost explorer to help us track costs by account_type, application, product_name and environment, at organization level.  The following tags are used:


| level                  | managed_by                           | account_type               | application                                      | product_name   | environment        |
|------------------------|--------------------------------------|----------------------------|--------------------------------------------------|----------------|--------------------|
| master_account         | hydra-telemetry-aws-ingest_terraform | prod                       | hydra-telemetry-aws-master                       | n/a            | n/a                |
| ops account            | hydra-telemetry-aws-ingest_terraform | prod                       | hydra-telemetry-aws-operations                   | n/a            | n/a                |
| analytics_account      | hydra-telemetry-aws-ingest_terraform | prod                       | hydra-telemetry-aws-analytics                    | n/a            | n/a                |
| game_account           | hydra-telemetry-aws-ingest_terraform | <account_type> (prod\|dev) | hydra-telemetry-aws-global                       | <product_name> | n/a                |
| game_environment       | hydra-telemetry-aws-ingest_terraform | <account_type> (prod\|dev) | hydra-telemetry-aws-<ingest\|processing\|global> | <product_name> | <environment_name> |
| game_environment_alias | hydra-telemetry-aws-ingest_terraform | <account_type> (prod\|dev) | hydra-telemetry-aws-ingest                       | <product_name> | <environment_name> |


The tags `product_name`, `account_type`, `application`, `environment` are used as cost allocation tags.

A tagging policy is also defined to ensure that all resources are tagged with the above tags. To see account compliance statuses, go to https://us-east-1.console.aws.amazon.com/resource-groups/tag-policies/ in master account.

To look for resources that do not have any application tag, you can use [Resource groups](https://us-east-1.console.aws.amazon.com/resource-groups/tag-editor/) and look for resources that have the tag "managed_by => hydra-telemetry-aws-ingest_terraform" and do not have the tag "application".
