from typing import Dict


def pydantic_error_to_api_error(error: Dict) -> Dict:
    if "loc" in error:
        location = error.pop("loc")
        if len(location) > 0 and location[0] == "__root__":
            location = location[1:]
        error["location"] = location

    if "msg" in error:
        error["message"] = error.pop("msg")

    if "ctx" in error:
        error["context"] = error.pop("ctx")

    return error
