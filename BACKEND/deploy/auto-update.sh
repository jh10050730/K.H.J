#!/bin/sh
# K.H.J 백엔드 자동 배포 (학교 xquare 서버, /srv/khj-backend).
#
# cron으로 5분마다 실행한다. GitHub Actions가 테스트를 통과시킨 커밋만 deploy-backend 브랜치로 올리므로,
# 이 스크립트는 그 브랜치가 바뀌었을 때만 코드를 받아 api 컨테이너를 다시 빌드한다.
# 실패하면 이전 코드로 되돌리고, 같은 커밋은 다시 시도하지 않는다.
# .env / compose 파일은 건드리지 않는다. 새 환경 변수는 compose.override.yaml에도 직접 추가해야 한다.
#
# 설치(한 번만):
#   curl -fsSL https://raw.githubusercontent.com/jh10050730/K.H.J/main/BACKEND/deploy/auto-update.sh -o /srv/khj-backend/auto-update.sh
#   chmod +x /srv/khj-backend/auto-update.sh
#   (crontab -l 2>/dev/null | grep -v khj-backend/auto-update.sh; echo '*/5 * * * * /srv/khj-backend/auto-update.sh >> /var/log/khj-auto-update.log 2>&1') | crontab -
# 기록 보기: tail -n 20 /var/log/khj-auto-update.log

set -u
REPO="jh10050730/K.H.J"
BRANCH="deploy-backend"
DIR="/srv/khj-backend"

exec 9>/tmp/khj-auto-update.lock
flock -n 9 || exit 0
cd "$DIR" || exit 1

log() { echo "$(date '+%F %T') $*"; }

latest=$(curl -fsS -m 20 -H 'Accept: application/vnd.github.sha' \
  "https://api.github.com/repos/$REPO/commits/$BRANCH" 2>/dev/null) || { log "GitHub 확인 실패(잠시 후 다시 시도)"; exit 0; }
case "$latest" in
  ""|*[!0-9a-f]*) log "GitHub 응답이 이상함: $latest"; exit 0 ;;
esac

current=$(cat .deployed-sha 2>/dev/null || echo none)
failed=$(cat .failed-sha 2>/dev/null || echo none)
[ "$latest" = "$current" ] && exit 0
[ "$latest" = "$failed" ] && exit 0

log "새 버전 $latest 배포 시작 (현재 $current)"
tmp=$(mktemp -d)
if ! curl -fsSL -m 180 "https://codeload.github.com/$REPO/tar.gz/$latest" | tar xz -C "$tmp" --strip-components=1 \
   || [ ! -f "$tmp/BACKEND/main.py" ]; then
  log "코드 내려받기 실패"
  rm -rf "$tmp"
  exit 0
fi

rm -rf source/BACKEND.prev
mv source/BACKEND source/BACKEND.prev
cp -r "$tmp/BACKEND" source/BACKEND
rm -rf "$tmp"

if docker compose up -d --build --no-deps --force-recreate --wait api; then
  echo "$latest" > .deployed-sha
  rm -f .failed-sha
  log "배포 완료 $latest"
else
  echo "$latest" > .failed-sha
  log "배포 실패 $latest -> 이전 버전으로 되돌림"
  rm -rf source/BACKEND
  mv source/BACKEND.prev source/BACKEND
  docker compose up -d --build --no-deps --force-recreate --wait api || log "되돌리기도 실패. 직접 확인이 필요합니다."
fi
