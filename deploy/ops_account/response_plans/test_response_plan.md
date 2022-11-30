## Reason

Data is being lost because API 422 response rates are too high.
Note that HTTP response status will be 422 if there's at least one incorrect event, but this does not mean all events in the payload were incorrect. This could be improved by creating custom metrics at Lambda log level.

## How to investigate

Connect to product account, then use [Cloudwatch console](https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#xray:traces) to fetch samples of error traces (adjust time window if necessary). 
Trace can be filtered using 
```http.status != 200 AND http.method = "POST"```

Click on a trace, scroll down to "Logs" section.
A log entry with prefix `/aws/lambda/main-telemetry` will contain details about data validation error, that can be sent to product/game team (it is useful to include `build` number so product/game team can know what version of the game caused the error).


