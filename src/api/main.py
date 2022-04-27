from fastapi import FastAPI
from api.v1.routers import router
from mangum import Mangum

app = FastAPI(title="telemetry-poc", description="Event capture")
app.include_router(router, prefix="/v1")


@app.get("/")
def read_root():
    return {"Hello Events": "from FastAPI & API Gateway"}


# to make it work with Amazon Lambda, we create a handler object
handler = Mangum(app=app)
