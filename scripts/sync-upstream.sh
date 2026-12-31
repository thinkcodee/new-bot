#!/usr/bin/env bash
# 将上游 zhukunpenglinyutong/new-bot 的 main 同步到当前 fork 的 main。
# 用法：./scripts/sync-upstream.sh [--check-only]
#   --check-only  只检测是否有新提交，不执行合并与推送；有更新时退出码为 2。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/zhukunpenglinyutong/new-bot.git}"
CHECK_ONLY="${1:-}"

if ! git remote get-url upstream >/dev/null 2>&1; then
  git remote add upstream "$UPSTREAM_URL"
fi

git fetch upstream main
AHEAD="$(git rev-list --count HEAD..upstream/main)"

if [ "$AHEAD" -eq 0 ]; then
  echo "UP_TO_DATE: $(git rev-parse --short HEAD)"
  exit 0
fi

echo "UPSTREAM_AHEAD: $AHEAD commit(s), target $(git rev-parse --short upstream/main)"
if [ "$CHECK_ONLY" = "--check-only" ]; then
  exit 2
fi

CURRENT="$(git branch --show-current)"
if [ "$CURRENT" != "main" ]; then
  git checkout main
fi

if git merge --no-edit upstream/main; then
  git push origin main
  echo "SYNCED: main -> $(git rev-parse --short upstream/main)"
else
  git merge --abort || true
  echo "CONFLICT: manual resolution required" >&2
  exit 1
fi

if [ "$CURRENT" != "main" ]; then
  git checkout "$CURRENT"
fi
