## Migration procedure

This is a no downtime migration. 

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `./deploy/game_environment.py apply` to provision resources
- [ ] Update `ci.yml`
- [ ] Update `prod` branch


## Environments to update

Update environment from the least to the most sensitive.

- [x] insights-dev
- [x] insights-da_1
- [x] dragon-dev
- [x] infrapackman-dev
- [x] ember-dev
- [x] oni-dev
- [x] hydraservices-prod
