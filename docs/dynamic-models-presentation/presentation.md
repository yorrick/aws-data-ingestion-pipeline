# Telemetry Ingest

---

# What is Hydra Telemetry Ingest?

## Capture data from 
 - Games
 - Services
 - Website

## Make it available for 
 - Processing
 - Analysis

---

# What are dynamic models?

## What are models/schemas? 

A way to validate JSON payload that are sent to Ingest API

## Why validate data at API level? 

We need validation so we can easily process the data
- No corrupted data
- No missing fields
- No wrong types
- No manual fix of data

---

# Actual workflow: static models

## Requires knowledge of

- Python
- Git Pull Requests
- Pydantic
- FastAPI
- General structure of the project
- Python unit tests

---

Short version, this is what it looks like:

```python
class ClientPerformanceEvent(ClientEvent):
    event_name: Literal['client_performance'] = 'client_performance'

    pos_x: condecimal(decimal_places=9) = Field(
        description='X position of the character in the current map',
        default=...,
        bq_type='NUMERIC',
        bq_mode='REQUIRED'
    )

    area_name: str = Field(
        description='Name of the area of the map (ie. mines, town, home)',
        default=...,
        bq_type='STRING',
        bq_mode='REQUIRED'
    )

    players_in_session: List[str] = Field(
        description='The player IDs in this session',
        default=...,
        bq_type='STRING',
        bq_mode='REPEATED'
    )
```

---

## Other downsides

- Breaking changes have to be detected manually
- Requires PR review and redeploy
- Requires a lot of involvement from Hydra Engineers/Analysts
- Feedback os very slow for Game teams (couple of days usually)


---

# New workflow: dynamic models

- Self serve for Game teams
- Hydra Engineers and Analysts are involved for event design, not for PR review and re-deploys
- Fast feedback for Game teams (less than a minute, the time it takes to send an HTTP request really)
- Only knowledge of model JSON schema is required

---

# Demo

To define a model, we just send this payload to the Ingest Model API:

```bash
cat docs/dynamic-models-presentation/animal-model.json | jq -C
```



---

Then, we get back a response with sample payload to send events that match the model:

```bash
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/model --data @docs/dynamic-models-presentation/animal-model.json | jq -C
```

---

We can then send events that match the model, such as this:

```bash
cat docs/dynamic-models-presentation/animals.json | jq -C
```

---

Note: Data is buffered, and will appear in the database after 1-2 minutes.

```bash
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events --data @docs/dynamic-models-presentation/animals.json | jq -C
```


---


Validation errors are returned in the response body, for example if you send

```bash
cat docs/dynamic-models-presentation/animals-2.json | jq -C
```


---

You get

```bash
curl -H "Content-Type: application/json" -H "X-API-Key: $API_KEY" -X POST $API_ENDPOINT/v1/events --data @docs/dynamic-models-presentation/animals-2.json | jq -C
```


---


# Results

## Data can be fetched in the database (Athena)
## Debugging is very easy (XRay)

---

# More to come:

- Facilitate handling of breaking changes & data migration
- Full support of versioning (needed in prod when we want schemas to evolve)
- A nice UI
- Shortcuts to add sets of common fields
