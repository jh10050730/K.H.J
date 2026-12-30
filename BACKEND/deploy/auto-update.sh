#!/bin/sh
# K.H.J 백엔드 자동 배포 (학교 xquare 서버, /srv/khj-backend).
#
# cron으로 5분마다 실행한다. GitHub Actions가 테스트를 통과시킨 커밋만 deploy-backend 브랜치로 올리고,
# 그 브랜치의 BACKEND/VERSION에 main 커밋 번호를 적는다. 이 스크립트는 VERSION이 바뀌었을 때만
# 코드를 받아 api 컨테이너를 다시 빌드한다. 실패하면 이전 코드로 되돌리고, 같은 버전은 다시 시도하지 않는다.
# 배포에 성공하면 이 스크립트도 새 코드의 것으로 스스로 바꾼다.
# .env / compose 파일은 건드리지 않는다. 새 환경 변수는 compose.override.yaml에도 직접 추가해야 한다.
#
# 설치·갱신(한 번만):
#   curl -fsSL https://raw.githubusercontent.com/jh10050730/K.H.J/main/BACKEND/deploy/auto-update.sh -o /srv/khj-backend/auto-update.sh && chmod +x /srv/khj-backend/auto-update.sh
#   (crontab -l 2>/dev/null | grep -v khj-backend/auto-update.sh; echo '*/5 * * * * /srv/khj-backend/auto-update.sh >> /var/log/khj-auto-update.log 2>&1') | crontab -
# 기록 보기: tail -n 20 /var/log/khj-auto-update.log ; cat /srv/khj-backend/.last-check
# 실패한 버전을 다시 시도: rm -f /srv/khj-backend/.failed-sha
# 배포된 버전은 밖에서도 보인다: curl https://khj-backend.onrender.com/health  → "version"

set -u
REPO="jh10050730/K.H.J"
BRANCH="deploy-backend"
DIR="/srv/khj-backend"

cd "$DIR" || exit 1
log() { echo "$(date '+%F %T') $*"; }
status() { echo "$(date '+%F %T') $*" > .last-check; }

# 이전 실행이 아직 돌고 있으면 건너뛴다. 아래 명령마다 시간 제한이 있어 영원히 붙잡히지 않는다.
exec 9>/tmp/khj-auto-update.lock
flock -n 9 || { status "이전 실행이 아직 진행 중이라 건너뜀"; exit 0; }

# 새 버전 확인: raw 파일은 GitHub API 호출 한도(로그인 없이 IP당 시간당 60회)에 걸리지 않는다.
latest=$(curl -fsS -m 20 "https://raw.githubusercontent.com/$REPO/$BRANCH/BACKEND/VERSION?t=$(date +%s)" 2>/dev/null | tr -d '[:space:]')
case "$latest" in
  ""|*[!0-9a-f]*)
    # VERSION이 아직 없는 예전 배포 브랜치이면 API로 커밋 번호를 본다.
    latest=$(curl -fsS -m 20 -H 'Accept: application/vnd.github.sha' \
      "https://api.github.com/repos/$REPO/commits/$BRANCH" 2>/dev/null) \
      || { log "GitHub 확인 실패(잠시 후 다시 시도)"; status "GitHub 확인 실패"; exit 0; }
    ;;
esac
case "$latest" in
  ""|*[!0-9a-f]*) log "GitHub 응답이 이상함: $latest"; status "GitHub 응답 이상"; exit 0 ;;
esac

current=$(cat .deployed-sha 2>/dev/null || echo none)
failed=$(cat .failed-sha 2>/dev/null || echo none)
[ "$latest" = "$current" ] && { status "최신 $latest (배포됨)"; exit 0; }
[ "$latest" = "$failed" ] && { status "최신 $latest 은 배포 실패한 버전이라 건너뜀(.failed-sha 지우면 재시도)"; exit 0; }

log "새 버전 $latest 배포 시작 (현재 $current)"
status "배포 중 $latest"
tmp=$(mktemp -d)
if ! curl -fsSL -m 300 "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" | tar xz -C "$tmp" --strip-components=1 \
   || [ ! -f "$tmp/BACKEND/main.py" ]; then
  log "코드 내려받기 실패"
  status "코드 내려받기 실패 $latest"
  rm -rf "$tmp"
  exit 0
fi

rm -rf source/BACKEND.prev
mv source/BACKEND source/BACKEND.prev
cp -r "$tmp/BACKEND" source/BACKEND
rm -rf "$tmp"

# 빌드·기동이 멈추면 15분 뒤 실패로 보고 되돌린다.
if timeout 900 docker compose up -d --build --no-deps --force-recreate --wait api; then
  echo "$latest" > .deployed-sha
  rm -f .failed-sha
  log "배포 완료 $latest"
  status "배포 완료 $latest"
  # 스크립트도 새 코드의 것으로 바꾼다(새 파일로 바꿔 끼워, 지금 실행 중인 스크립트는 그대로 끝난다).
  new_script="source/BACKEND/deploy/auto-update.sh"
  if [ -f "$new_script" ] && ! cmp -s "$new_script" "$DIR/auto-update.sh"; then
    cp "$new_script" "$DIR/auto-update.sh.new" && chmod +x "$DIR/auto-update.sh.new" \
      && mv "$DIR/auto-update.sh.new" "$DIR/auto-update.sh" && log "배포 스크립트도 갱신함"
  fi
else
  echo "$latest" > .failed-sha
  log "배포 실패 $latest -> 이전 버전으로 되돌림"
  docker compose logs --tail 40 api 2>&1 | sed 's/^/    /'
  status "배포 실패 $latest (이전 버전으로 되돌림)"
  rm -rf source/BACKEND
  mv source/BACKEND.prev source/BACKEND
  timeout 900 docker compose up -d --build --no-deps --force-recreate --wait api || log "되돌리기도 실패. 직접 확인이 필요합니다."
fi
