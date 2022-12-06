

## Migration procedure

- [ ] `./deploy/credentials.py environment <account-name> <environment> | source`
- [ ] `./deploy/game_environment.py apply --var validate_acm_certificate false` to create certificate
- [ ] `./deploy/credentials.py environment | source`
- [ ] `./deploy/credentials.py master-account | source`
- [ ] `./deploy/phx_master_account.py create-ns-records-for-game-environment`
- [ ] `./deploy/credentials.py environment | source`
- [ ] `./deploy/game_environment.py apply --var validate_acm_certificate true` to create resources for domain name
- [ ] `./deploy/credentials.py environment | source`
- [ ] `echo $API_ENDPOINT | tr -d '\n' | pbcopy` Update Postman environment
- [ ] Test sending Ping event with Postman (please not that it can take a couple of minutes for DNS A record to propagate)
- [ ] Communicate with user for client facing environments


## Environments to update

Update environment from the least to the most sensitive.

- [x] insights-da_1
- [x] insights-dev
- [x] dragon-dev
- [x] ember-dev
- [x] infrapackman-dev
- [x] oni-dev
- [x] hydraservices-prod
