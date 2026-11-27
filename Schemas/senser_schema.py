import math
from datetime import datetime
from typing import Annotated, Literal

from pydantic import (
    AfterValidator,
    AliasChoices,
    BaseModel,
    ConfigDict,
    Field,
    FiniteFloat,
    field_validator,
    model_validator,
)

from Schemas.fields import DeviceID
from services.common import utc

SensorState = Literal["used", "not_used", "paused", "error", "completed", "stopped"]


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
    model_config = ConfigDict(extra="forbid")

    state: SensorState
    Vibration: bool
    V_data_before: list[FiniteFloat] = Field(min_length=3, max_length=3, validation_alias=AliasChoices("V_Data_before", "V_data_before"))
    V_data_after: list[FiniteFloat] = Field(min_length=3, max_length=3, validation_alias=AliasChoices("V_Data_After", "V_data_after"))
    Current: bool
    C_data: str = Field(max_length=64, validation_alias=AliasChoices("C_Data", "C_data"))
    device_id: DeviceID | None = None
    measured_at: MeasuredAt | None = None
    sensor_error: str | None = Field(default=None, max_length=255)

    @field_validator("C_data")
    @classmethod
    def valid_current(cls, value):
        try:
            current = float(value)
        except ValueError:
            raise ValueError("전류값은 숫자 문자열이어야 합니다.") from None
        if not math.isfinite(current) or current < 0:
            raise ValueError("전류값은 유한한 0 이상의 값이어야 합니다.")
        return value

    @model_validator(mode="after")
    def consistent_detection(self):
        if self.state == "used" and not (self.Current and self.Vibration):
            raise ValueError("사용 중 상태는 전류와 진동이 동시에 감지되어야 합니다.")
        if self.state in {"not_used", "completed", "stopped"} and self.Current and self.Vibration:
            raise ValueError("전류와 진동이 모두 감지된 상태는 사용 종료로 처리할 수 없습니다.")
        return self
