"""Environment settings; never replace an existing process environment value."""
import os
from pathlib import Path

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent
load_dotenv(Path(os.getenv("JHY_ENV_FILE", str(BASE_DIR / ".env"))))


def flag(name: str, default: bool = False) -> bool:
    return os.getenv(name, str(default)).lower() in {"true", "1", "yes"}


def admin_emails() -> set[str]:
    return {value.strip().lower() for value in os.getenv("ADMIN_EMAILS", "").split(",") if value.strip()}


def allowed_email_domains() -> set[str]:
    """가입·로그인을 허용할 이메일 도메인(쉼표 구분). 기본은 학교 메일(dsm.hs.kr), 빈 값이면 제한하지 않는다."""
    value = os.getenv("ALLOWED_EMAIL_DOMAINS", "dsm.hs.kr")
    return {domain.strip().lower().lstrip("@") for domain in value.split(",") if domain.strip()}


def email_domain_allowed(email: str) -> bool:
    """허용 도메인의 이메일이거나 ADMIN_EMAILS에 등록된 관리자면 True.

    관리자 계정은 학교 메일이 아니어서 예외로 둔다. 일반 사용자와 회원가입은 학교 메일만 된다.
    """
    email = email.strip().lower()
    domains = allowed_email_domains()
    if not domains or email in admin_emails():
        return True
    return email.rpartition("@")[2] in domains


def school_email_message() -> str:
    domains = ", ".join("@" + domain for domain in sorted(allowed_email_domains()))
    return f"학교 이메일({domains})로만 이용할 수 있습니다."
