#!/bin/bash
# Сборка cfe с именем файла = версии расширения из Configuration.xml
# Использование: bash scripts/build-release.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

VERSION=$(grep -m1 '<Version>' "$ROOT/src/cfe/Configuration.xml" \
  | sed 's/.*<Version>[[:space:]]*//' | sed 's/[[:space:]]*<\/Version>.*//' | tr -d '\r\n')

if [ -z "$VERSION" ]; then
  echo "Ошибка: не удалось прочитать версию из src/cfe/Configuration.xml" >&2
  exit 1
fi

OUT="$ROOT/build/http_HTTPСервер-$VERSION.cfe"

CF_BUILD=$(find ~/.claude/skills/cf-build/scripts -name cf-build.sh 2>/dev/null | head -1)
if [ -z "$CF_BUILD" ]; then
  echo "Ошибка: cf-build.sh не найден в ~/.claude/skills/cf-build/" >&2
  exit 1
fi

PARENT_CF_ARG=""
if [ -f "$ROOT/ut_cf.cf" ]; then
  PARENT_CF_ARG="--parent-cf $ROOT/ut_cf.cf"
fi

# shellcheck disable=SC2086
bash "$CF_BUILD" \
  --src "$ROOT/src/cfe" \
  --out "$OUT" \
  --extension http_HTTPСервер \
  $PARENT_CF_ARG

# В build/ держим только 2 последних cfe; остальные → build/archive/
mkdir -p "$ROOT/build/archive"
# shellcheck disable=SC2010
ls -1t "$ROOT/build/"http_HTTPСервер-*.cfe 2>/dev/null \
  | tail -n +3 \
  | while IFS= read -r OLD; do
      mv "$OLD" "$ROOT/build/archive/" 2>/dev/null && echo "[archive] $(basename "$OLD")"
    done

echo "Версия: $VERSION"
echo "Файл:   $OUT"
echo ""
echo "Следующий шаг:"
echo "  git add \"$OUT\""
echo "  git commit -m \"build: $VERSION\""
echo "  git tag v$VERSION && git push origin main v$VERSION"
