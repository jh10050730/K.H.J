> 2026-12-30 현재 기준: 운영 기본 주소는 Render `https://khj-backend.onrender.com`이며 남자 세탁실 26자리 ID가 매핑돼 있습니다(실제 등록/설치와 구별). 여자 세탁실·센서 보정·실기기 인수는 이번 범위에서 제외합니다. 미지원 재알림/방해 금지/소리/진동 조작은 제거하고 안내로 대체했습니다. Android 서명 APK/GitHub 릴리스, 구독 1명, 푸시 탭 갱신 동작을 유지합니다. 아래 과거 기록의 옛 서버·demo-01 한 대·없는 API·Git 미사용 설명은 당시 이력이며 현재 명세가 아닙니다. 최신 범위는 FRONTEND/README.md와 docs/backend-issues.md를 따릅니다.

# Design QA — J.H.Y Flutter

## Target

- Reference: 사용자가 제공한 건조기 현황, 공지/알림, 마이페이지/설정 화면 이미지와 J.H.Y Figma 파일
- Implementation: Flutter Android + Web
- Primary viewport: 393 × 852
- Secondary viewport: 360 × 800
- Figma frames checked in the desktop file: home `148:1427` (393 × 852), notice/alert `264:1527` and `337:1234` (393 × 852), settings `253:1571` (393 × 1043 scroll frame)

## Visual comparison

- Side-by-side comparison: `qa/home-comparison.png`
- Reference crop: `qa/reference-home.png`
- Flutter capture: `qa/flutter-home.png`
- The black canvas, typography hierarchy, purple/cyan/green/red status palette, laundry-map layering, tabs, cards, and pill bottom navigation match the supplied direction.
- The web capture intentionally does not include the operating-system status bar or home indicator. Android uses the configured black system bars.

## Interaction QA

- Login form validation and login navigation: passed
- Laundry-room tab switching and machine selection feedback: passed
- Separate front/rear dryer layouts for men's laundry rooms 1 and 2: passed
- Notice/alert tab switching and alert confirmation: passed
- Bottom navigation and drawer navigation: passed
- Profile edit, settings toggles, re-alert timing, and logout: passed
- Console errors/warnings at 393 × 852 and 360 × 800: none

## Build QA

- `flutter analyze`: passed, no issues
- `flutter test`: passed
- `flutter build web --release`: passed
- `flutter build apk --debug`: passed

## Final result

과거 검증 결과는 Passed. 현재 통합의 로컬 검증은 단위/위젯 테스트와 정적 분석이며, APK/iOS/펌웨어 빌드는 CI에서 확인합니다. 최신 실기기 시각 검증을 수행했다는 뜻은 아닙니다.
