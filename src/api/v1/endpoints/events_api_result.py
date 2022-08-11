from dataclasses import dataclass
from typing import Optional

from api.models import deserialize_store_model, TelemetryModel


@dataclass
class APIResult:
    def to_dict(self) -> dict[str, ...]:
        raise NotImplementedError()

    @property
    def is_success(self) -> bool:
        raise NotImplementedError()


@dataclass
class SuccessApiResult(APIResult):
    event_id: str
    event_obj: Optional[TelemetryModel] = None

    def to_dict(self) -> dict[str, ...]:
        return {"event_id": self.event_id}

    @property
    def is_success(self) -> bool:
        return True


@dataclass
class FailureApiResult(APIResult):
    error_code: str
    error_message: str

    def to_dict(self) -> dict[str, ...]:
        return {"error_code": self.error_code, "error_message": self.error_message}

    @property
    def is_success(self) -> bool:
        return False
