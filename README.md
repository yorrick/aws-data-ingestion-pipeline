## Telemetry pipeline proof of concept

This will be deployed on AWS.

### Deploy

Install Terraform 1.1.5, configure your AWS credentials, then run 

```
terraform -chdir=deploy init
terraform -chdir=deploy apply
```

Then, deploy API (terraform does not do it):


