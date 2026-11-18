import math
from datetime import datetime
from typing import Annotated, Literal

from pydantic import (
    AfterValidator,
    AliasChoices,
    BaseModel,
    Field,
    FiniteFloat,
    field_validator,
    model_validator,
)

from Schemas.fields import DeviceID
from services.common import utc

SensorState = Literal["used", "not_used", "paused", "error", "completed", "stopped", "unavailable"]


def valid_measured_at(value: datetime) -> datetime:
    try:
        year = utc(value).year
    except OverflowError:
        year = 0
    if year < 1000:
        raise ValueError("측정 시각은 MySQL DATETIME 범위 안의 UTC 시각이어야 합니다.")
    return value


MeasuredAt = Annotated[datetime, AfterValidator(valid_measured_at)]


class Device_State(BaseModel):
    state: SensorState
    Vibration: bool | None = None
    V_data_before: list[FiniteFloat] | None = Field(
        default=None, min_length=3, max_length=3, validation_alias=AliasChoices("V_Data_before", "V_data_before"))
    V_data_after: list[FiniteFloat] | None = Field(
        default=None, min_length=3, max_length=3, validation_alias=AliasChoices("V_Data_After", "V_data_after"))
    Current: bool | None = None
    C_data: str | None = Field(default=None, max_length=64, validation_alias=AliasChoices("C_Data", "C_data"))
    device_id: DeviceID | None = None
    measured_at: MeasuredAt | None = None
    sensor_error: str | None = Field(default=None, max_length=255)
    vibration_hz: FiniteFloat | None = Field(default=None, ge=0)
    elapsed_seconds: int | None = Field(default=None, ge=0, le=2_147_483_647, strict=True)
    remaining_seconds: int | None = Field(default=None, ge=0, le=2_147_483_647, strict=True)
    progress: FiniteFloat | None = Field(default=None, ge=0, le=1)

    @field_validator("C_data", mode="before", json_schema_input_type=str | float | None)
    @classmethod
    def current_as_text(cls, value):
        if type(value) in (int, float):
            return str(value)
        return value

    @field_validator("C_data")
    @classmethod
    def valid_current(cls, value):
        if value is None:
            return value
        try:
            current = float(value)
        except ValueError:
            raise ValueError("전류값은 숫자 문자열이어야 합니다.") from None
        if not math.isfinite(current) or current < 0:
            raise ValueError("전류값은 유한한 0 이상의 값이어야 합니다.")
        return value

    @model_validator(mode="after")
    def paired_measurements(self):
        if (self.V_data_before is None) != (self.V_data_after is None):
            raise ValueError("측정 전후 가속도 배열을 함께 전송해 주세요.")
        return self
