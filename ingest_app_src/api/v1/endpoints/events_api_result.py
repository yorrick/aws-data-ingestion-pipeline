from dataclasses import dataclass
from typing import Optional, Any

from api.models import deserialize_store_model, TelemetryModel


@dataclass
class APIResult:
    def to_dict(self) -> dict[str, Any]:
        raise NotImplementedError()

    @property
    def is_success(self) -> bool:
        raise NotImplementedError()


@dataclass
class SuccessApiResult(APIResult):
    event_id: str
    event_obj: Optional[TelemetryModel] = None

    def to_dict(self) -> dict[str, Any]:
        return {"event_id": self.event_id}

    @property
    def is_success(self) -> bool:
        return True


@dataclass
class FailureApiResult(APIResult):
    error_code: str
    error_message: str
    # an id is not always given for a failure, when data validation fails
    event_id: Optional[str] = None

    def to_dict(self) -> dict[str, Any]:
        return {"error_code": self.error_code, "error_message": self.error_message}

    @property
    def is_success(self) -> bool:
        return False
