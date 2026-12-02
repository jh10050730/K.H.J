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

Passed.
