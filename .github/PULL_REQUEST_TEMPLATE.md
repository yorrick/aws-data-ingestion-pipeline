# Description

Please include a summary of the change and which issue is fixed. Please also include relevant motivation and context.

# Jira Issues
- LIVEOPS-XXX

# Checklist:

- [ ] I ran black code formatting
- [ ] I have performed a self-review of my own code
- [ ] I have made corresponding changes to the documentation, [README](https://github.com/PhoenixLabsCanada/hydra-telemetry-aws-ingest/blob/main/README.md), [docs](https://github.com/PhoenixLabsCanada/hydra-telemetry-aws-ingest/blob/main/docs/), [Confluence](https://phxlabs.atlassian.net/wiki/spaces/PC/pages/3484123147/Architecture+Design), and [Miro](https://miro.com/app/board/uXjVORVd80c=/)
- [ ] Which environment (AWS account / pipeline) was used to test this change?
- [ ] I have defined my resources in a TF module if it makes sense (so re-using it is easy) 
- [ ] I have checked that Infra/TF changes are indempotent (running apply twice does not create new resources appart from output changes)
- [ ] Provide an estimate of fixed monthly cost (optional), cost per TB ingested (optional), and cost per TB stored (optional) using the [AWS Pricing Calculator](https://calculator.aws/#/createCalculator)
- [ ] I have added the necessary documentation for deployment (if required) in the `docs/runbooks/` folder
