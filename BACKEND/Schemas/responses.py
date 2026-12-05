"""API 응답 형식(/docs에 표시). 엔드포인트가 실제로 돌려주는 JSON과 같아야 하며,
tests/conftest.py가 모든 테스트 응답을 이 모델로 검사한다(필드가 늘거나 빠지면 테스트 실패).

시각은 모두 UTC ISO 8601 문자열이며 끝에 Z가 붙는다(예: 2026-12-01T11:19:58.073290Z).
"""
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

Timestamp = Field(description="UTC ISO 8601, 끝에 Z (예: 2026-12-01T11:19:58.073290Z)")
DeviceStateName = Literal["used", "not_used", "paused", "error", "completed", "stopped"]


class Strict(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Result(Strict):
    success: bool
    message: str


class CodeCheckResult(Strict):
    """기존 Notion 명세의 오타 키 massage를 호환용으로 남기고, 같은 내용을 message에도 준다."""
    success: bool
    message: str
    massage: str = Field(description="message와 같은 값(이전 명세 호환용, message를 쓰세요)")


class MessageOnly(Strict):
    message: str


class LoginResult(Strict):
    message: str
    is_admin: bool
    verification_required: bool = Field(
        description="true면 관리자 2단계 로그인: code_email_options 중 하나를 code_email_index로 골라 다시 "
                    "로그인하면 그 주소로 인증번호를 보내고, POST /api/v1/users/login/verify로 확인해야 로그인된다")
    code_email_options: list[str] = Field(description="인증번호를 받을 수 있는 이메일(일부 가림). 관리자 2단계에서만 채움")
    code_sent: bool = Field(description="이번 요청으로 인증번호를 보냈으면 true")


class UserProfile(Strict):
    user_id: str = Field(description="UUID")
    email: str
    name: str
    number: str = Field(description="학번")
    gender: Literal["male", "female"] | None = Field(
        description="성별. 앱은 male이면 남자 세탁실만, female이면 여자 세탁실만 보여 준다. 성별 도입 전 가입자는 null")
    is_admin: bool


class DeviceStatus(Strict):
    device_id: str
    device_name: str
    state: str = Field(description="used·not_used·paused·completed·stopped, 센서 오류면 error, "
                                   "관리자 점검 중이면 unavailable, 보고 기록이 없으면 unknown")
    available: bool = Field(description="지금 사용 가능한지(온라인이고 점검·오류가 아니며 멈춰 있음)")
    unavailable: bool = Field(description="관리자가 사용 불가로 설정했는지")
    unavailable_reason: str | None
    sensor_error: str | None
    online: bool
    communication_error: bool = Field(description="장치 보고가 끊김(DEVICE_STALE_SECONDS 초과)")
    last_updated_at: str | None = Timestamp
    last_seen_at: str | None = Timestamp
    subscriber_count: int = Field(description="이 건조기를 선택(알림 구독)한 사용자 수")


class StateItem(Strict):
    device_id: str
    state: DeviceStateName
    updated_at: str = Timestamp


class StateReportData(Strict):
    deviceID: str
    state: DeviceStateName = Field(description="서버가 판정해 저장한 상태")
    reported_state: DeviceStateName = Field(description="장치가 보낸 상태")
    Vibration: bool
    V_Data_before: list[float]
    V_Data_After: list[float]
    Current: bool
    C_Data: str


class StateReport(Strict):
    success: bool
    message: str
    data: StateReportData


class DeviceKeyIssued(Strict):
    device_id: str
    device_key: str = Field(description="한 번만 표시된다. ESP32의 X-Device-Key로 설정")
    message: str


class StateChange(Strict):
    id: int
    state: str
    created_at: str = Timestamp
    unavailable_reason: str | None


class DeviceHistory(Strict):
    state_changes: list[StateChange]


class Notice(Strict):
    id: str = Field(description="UUID")
    title: str
    content: str
    pinned: bool
    image_url: str | None = Field(
        description="공지 사진 주소(서버 기준 경로, 사진이 없으면 null). 사진이 바뀌면 ?v= 값도 바뀐다.")
    created_at: str = Timestamp
    updated_at: str = Timestamp


class NoticeDeleted(Strict):
    success: bool


class Inquiry(Strict):
    id: str = Field(description="UUID")
    device_id: str | None
    error_type: str
    title: str
    content: str
    status: str
    created_at: str = Timestamp
    updated_at: str = Timestamp


class Reporter(Strict):
    user_id: str = Field(description="UUID")
    name: str
    number: str


class AdminInquiry(Inquiry):
    reporter: Reporter | None


class NotificationItem(Strict):
    id: str = Field(description="UUID")
    type: Literal["run_end"] = Field(description="run_end: 건조 완료·작동 중단")
    device_id: str | None
    state: DeviceStateName | None = Field(description="run_end면 completed 또는 stopped")
    title: str
    body: str
    read: bool = Field(description="읽음 여부(POST /api/v1/notifications/read로 표시)")
    created_at: str = Timestamp


class ReadResult(Strict):
    success: bool
    updated: int = Field(description="새로 읽음 처리된 알림 수")


class AppInfo(Strict):
    app_version: str
    terms_url: str | None
    privacy_url: str | None
    poll_interval_seconds: int = Field(description="앱이 상태를 다시 조회할 간격(초)")


class Health(Strict):
    status: str
    version: str = Field(description="배포된 main 커밋 번호(로컬 실행은 dev)")


# (메서드, 경로) → 200 응답 형식
RESPONSES: dict[tuple[str, str], object] = {
    ("POST", "/"): str,
    ("GET", "/health"): Health,
    ("GET", "/api/v1/info"): AppInfo,
    # 회원가입·로그인
    ("POST", "/api/v1/signup/email"): Result,
    ("POST", "/api/v1/check/email_code"): CodeCheckResult,
    ("POST", "/api/v1/users/signup"): Result,
    ("POST", "/api/v1/users/login"): LoginResult,
    ("POST", "/api/v1/users/login/verify"): LoginResult,
    ("POST", "/api/v1/logout"): MessageOnly,
    ("POST", "/api/v1/forget/password"): Result,
    ("POST", "/api/v1/forget/check/email_code"): CodeCheckResult,
    ("POST", "/api/v1/change/password_auth"): Result,
    ("POST", "/api/v1/change/password"): Result,
    # 내 정보
    ("GET", "/api/v1/users/me"): UserProfile,
    ("PATCH", "/api/v1/users/me"): UserProfile,
    ("DELETE", "/api/v1/users/me"): Result,
    ("POST", "/api/v1/push-tokens"): Result,
    ("DELETE", "/api/v1/push-tokens"): Result,
    ("GET", "/api/v1/notifications"): list[NotificationItem],
    ("POST", "/api/v1/notifications/read"): ReadResult,
    # 건조기
    ("GET", "/api/v1/devices"): list[DeviceStatus],
    ("GET", "/api/v1/devices/{device_id}"): DeviceStatus,
    ("GET", "/api/v1/state/all"): list[StateItem],
    ("GET", "/api/v1/state/{device_id}"): StateItem,
    ("GET", "/api/v1/favorites"): list[DeviceStatus],
    ("POST", "/api/v1/favorites"): Result,
    ("POST", "/api/v1/faverite"): Result,
    ("DELETE", "/api/v1/favorites/{device_id}"): Result,
    ("GET", "/api/v1/subscribe/list"): list[DeviceStatus],
    ("POST", "/api/v1/subscribe/add"): Result,
    ("DELETE", "/api/v1/subscribe/delete"): Result,
    ("DELETE", "/api/v1/subscribe/delete/{device_name}"): Result,
    # 공지·문의
    ("GET", "/api/v1/notices"): list[Notice],
    ("GET", "/api/v1/notices/{notice_id}"): Notice,
    ("POST", "/api/v1/inquiries"): Inquiry,
    ("GET", "/api/v1/inquiries"): list[Inquiry],
    # 관리자
    ("GET", "/api/v1/admin/devices"): list[DeviceStatus],
    ("GET", "/api/v1/admin/devices/{device_id}"): DeviceStatus,
    ("PATCH", "/api/v1/admin/devices/{device_id}/availability"): DeviceStatus,
    ("GET", "/api/v1/admin/devices/{device_id}/history"): DeviceHistory,
    ("POST", "/api/v1/admin/devices/{device_id}/key"): DeviceKeyIssued,
    ("GET", "/api/v1/admin/notices"): list[Notice],
    ("POST", "/api/v1/admin/notices"): Notice,
    ("PATCH", "/api/v1/admin/notices/{notice_id}"): Notice,
    ("DELETE", "/api/v1/admin/notices/{notice_id}"): NoticeDeleted,
    ("PUT", "/api/v1/admin/notices/{notice_id}/image"): Notice,
    ("DELETE", "/api/v1/admin/notices/{notice_id}/image"): Notice,
    ("GET", "/api/v1/admin/inquiries"): list[AdminInquiry],
    ("GET", "/api/v1/admin/inquiries/{inquiry_id}"): AdminInquiry,
    ("PATCH", "/api/v1/admin/inquiries/{inquiry_id}/status"): AdminInquiry,
    # 장치(ESP32)
    ("PATCH", "/api/v1/state/{device_id}"): StateReport,
}
