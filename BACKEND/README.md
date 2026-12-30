# J.H.Y 백엔드

기숙사 건조기의 현재 상태, 선택·취소, 관리자 점검 및 상태 변경 이력을 제공하는 FastAPI 서버입니다. 관리자와 일반 사용자는 같은 `POST /api/v1/users/login`을 사용합니다. 응답의 `is_admin`으로 권한을 알 수 있고 `GET /api/v1/users/me`로 로그인 세션을 확인할 수 있습니다.

## 운영 기준

운영 기본 주소는 Render `https://khj-backend.onrender.com`입니다. 학교 서버는 기본 대상이 아닙니다. 앱·펌웨어도 같은 주소를 사용합니다. `SEED_LAYOUT=1`은 남자 세탁실 26자리 중 없는 장치만 등록하고 `DEVICE_KEYS`는 지정 장치 키를 반영합니다. 이번 통합에서는 실제 등록·키 발급·데이터 이전을 실행하지 않았습니다. 장치 설치 수량과 온라인 여부는 별도로 확인해야 합니다.

## 로컬 실행

이 작업 폴더에 구성한 가상환경과 개발 DB를 다시 시작할 때는 아래 명령을 사용합니다.

```powershell
.\.venv-jhy\Scripts\python.exe scripts/local_mysql.py start
$env:JHY_ENV_FILE = (Resolve-Path .env.local).Path
.\.venv-jhy\Scripts\python.exe -m uvicorn main:app --host 127.0.0.1 --port 8000 --workers 1
```

처음 구성하는 환경에서는 Python 3.13을 준비하고 아래 명령을 실행합니다.

```powershell
py -3.13 -m venv .venv-jhy
.\.venv-jhy\Scripts\python.exe -m pip install -r requirements-dev.txt
.\.venv-jhy\Scripts\python.exe scripts/local_mysql.py setup
$env:JHY_ENV_FILE = (Resolve-Path .env.local).Path
.\.venv-jhy\Scripts\python.exe scripts/db.py init
.\.venv-jhy\Scripts\python.exe -m uvicorn main:app --host 127.0.0.1 --port 8000 --workers 1
```

- API 문서는 `http://127.0.0.1:8000/docs`에서 확인합니다.
- 프로젝트 전용 MySQL을 다시 시작하려면 `python scripts/local_mysql.py start`를 실행합니다. `status`와 `stop`은 해당 작업 폴더의 인스턴스를 대상으로 합니다.
- Workbench의 Standard TCP/IP 연결에 호스트 `127.0.0.1`, 포트 `3307`, 사용자 `jhy_app`, 기본 스키마 `jhy_development`를 지정합니다. 암호는 생성된 `.env.local`의 `DB_PASSWORD`입니다.
- 관리자 이메일은 기존 등록 계정의 이메일을 `ADMIN_EMAILS`에 쉼표로 구분해 설정한 후 서버를 재시작합니다. 공개 가입 요청에는 관리자 권한을 지정하는 필드가 없습니다.
- 장치 등록 명령은 `python scripts/manage.py add-device <device_id> "<device_name>"`입니다. 등록할 때 장치 인증키가 한 번 출력됩니다. 키를 잃어버리면 `python scripts/manage.py rotate-key <device_id>` 또는 관리자 API `POST /api/v1/admin/devices/{device_id}/key`로 새로 발급합니다.
- ESP32는 `PATCH /api/v1/state/{device_id}`에 `X-Device-Key: <장치 인증키>` 헤더를 붙여 상태를 보냅니다. 키가 없거나 틀리면 `401`입니다. 로컬 실행은 루프백 주소에 바인딩합니다.
- 장치가 `DEVICE_STALE_SECONDS`(기본 120초) 동안 보고하지 않으면 `communication_error`로 표시합니다. 시연용 장치는 `DEMO_DEVICE_IDS`(쉼표 구분)에 넣으면 이 검사에서 빠집니다. 실제 장치 ID는 넣지 않습니다.
- 인증 메일은 세 가지 방식 중 하나로 보냅니다(위에서부터 우선). 모두 `EMAIL_CODE_SECRET`가 필요합니다. Render 무료 플랜처럼 SMTP 포트(25·465·587)가 막힌 서버에서는 앞의 두 방식(HTTPS)을 씁니다.
  - **Brevo API:** `BREVO_API_KEY`와 보내는 주소 `MAIL_FROM`(Brevo에서 인증한 주소, 없으면 `GMAIL_ADDRESS`). 보내는 사람 이름은 `MAIL_FROM_NAME`(기본 `K.H.J`).
  - **Gmail 중계(Google Apps Script):** [docs/gmail-relay.gs](docs/gmail-relay.gs)를 웹 앱으로 배포하고 `MAIL_RELAY_URL`(https 웹 앱 URL)과 `MAIL_RELAY_SECRET`(스크립트 속성 `RELAY_SECRET`과 같은 값)을 설정합니다. 배포한 Gmail 계정으로 보내며 무료 Gmail은 하루 100통까지입니다. 중계는 6자리 인증번호만 받아 본문을 직접 만듭니다.
  - **Gmail SMTP:** 위 설정이 없으면 `GMAIL_ADDRESS`, `GMAIL_APP_PASSWORD`로 `smtp.gmail.com:465`에 보냅니다.
- 푸시 알림(FCM)은 Firebase 콘솔 → 프로젝트 설정 → 서비스 계정에서 받은 키 JSON 전체를 `FCM_SERVICE_ACCOUNT_JSON`에 넣으면 켜집니다. 없으면 알림만 보내지 않습니다. 앱 연동 방법은 [푸시 알림 안내](docs/push-notifications.md)에 있습니다.
- 인증 상태는 프로세스 메모리에 저장되므로 단일 워커를 사용합니다. 프로세스가 재시작되면 인증번호를 다시 요청해야 합니다.

## 스키마와 검증

`scripts/db.py init`은 빈 스키마를 초기화합니다. 이전 스키마로 만든 DB는 `database/migrations/`의 SQL을 순서대로 적용합니다. 기존 스키마가 있으면 구조를 비교합니다. 신규 설치용 DDL은 [MySQL용 SQL](database/schema.sql)에서 확인할 수 있습니다. `scripts/db.py check`는 테이블, 컬럼, 기본 키와 외래 키를 SQLAlchemy 메타데이터와 비교합니다.

```powershell
.\.venv-jhy\Scripts\python.exe -m pytest -q
$env:TEST_USE_MYSQL = '1'
.\.venv-jhy\Scripts\python.exe -m pytest -q
```

기본 테스트는 SQLite를 사용합니다. MySQL 모드는 전용 `jhy_test` 스키마를 쓰고 SMTP 요청은 테스트 대역으로 확인합니다. 기능 범위와 API는 [구현 대조표](docs/implementation.md)에서 확인할 수 있습니다.
