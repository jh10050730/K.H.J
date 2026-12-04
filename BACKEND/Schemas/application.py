from typing import Annotated, Literal

from pydantic import AfterValidator, BaseModel, ConfigDict, Field

from Schemas.fields import DeviceID, Gender, Name, StudentNumber, nonblank

Title = Annotated[str, Field(min_length=1, max_length=200), AfterValidator(nonblank)]
Content = Annotated[str, Field(min_length=1, max_length=10000), AfterValidator(nonblank)]


class ProfilePatch(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: Name | None = None
    number: StudentNumber | None = None
    gender: Gender | None = None


class NoticeCreate(BaseModel):
    title: Title
    content: Content
    # 새 공지는 기본으로 홈 화면에 고정된다(앱 홈의 공지 띠). false로 보내면 목록에만 올라간다.
    pinned: bool = True


class NoticePatch(BaseModel):
    title: Title | None = None
    content: Content | None = None
    pinned: bool | None = None


class InquiryCreate(BaseModel):
    device_id: DeviceID | None = None
    error_type: Annotated[str, Field(min_length=1, max_length=64), AfterValidator(nonblank)]
    title: Title | None = None
    content: Content


class InquiryStatus(BaseModel):
    status: Literal["unread", "reviewing", "resolved"]


class AvailabilityPatch(BaseModel):
    unavailable: bool
    reason: Annotated[str, Field(min_length=1, max_length=255), AfterValidator(nonblank)] | None = None

