## Motivation

We want to make sure that the production environment is ready to handle the load, even though the ingest pipeline scales out automatically.

### Factors

#### WAF

Web application firewall rate limiting rule must be set to a sensible value. This rate limit is per IP.

#### API Gateway throttling

See https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-request-throttling.html for details.

 - Account level: the default value is 10000 in us-east-1 where we operate, which is ok.
 - API/Stage level: API Gateway throttling must be set to a sensible value. This rate limit is per API per stage (). No throttling is set by default.
 - Per-client level: we do not have throttling setup for API keys (with usage plans)

#### Lambda

We recommend to set Lambda concurrent execution limit to 8000 (ask for a quota increase)

#### DynamoDB

DynamoDB is configured in "PAY_PER_REQUEST" (on demand) mode, and load should be negligible.

#### Kinesis

We need to increase Kinesis shard count to at least 128, while the default initial capacity is 4. This is due to the fact that we use Kinesis on-demand, which means shard capacity can double every 15 minutes (https://aws.amazon.com/kinesis/data-streams/faqs/, "Q: How do data streams scale in on-demand mode to handle increase in write throughput?"), which might not be fast enough to handle the load.

To do this, using the web console, switch said stream to "provisioned" mode, and then set the shard count to 128 by successively doubling the shard count until reaching 128 (going higher than 128 is not possible because switch back to on-demand mode with more than 200 shards is not allowed). Then, switch back to on-demand mode.
