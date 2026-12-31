#!/usr/bin/env bash
# 只查上游有没有新提交，不下载源码、不写 vendor
# 输出 changed / upstream_sha 给 CI（本地运行则打印）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

out_kv() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    printf '%s=%s\n' "$1" "$2" >>"$GITHUB_OUTPUT"
  fi
  printf '[kv] %s=%s\n' "$1" "$2"
}

command -v git >/dev/null 2>&1 || {
  echo "[error] 缺少 git"
  exit 1
}
command -v jq >/dev/null 2>&1 || {
  echo "[error] 缺少 jq"
  exit 1
}

REPO="$(jq -r '.repo // empty' upstream.json)"
BRANCH="$(jq -r '.branch // "main"' upstream.json)"

if [ -z "$REPO" ]; then
  echo "[error] upstream.json 的 repo 字段留空"
  exit 1
fi

REMOTE_SHA="$(git ls-remote "$REPO" "refs/heads/$BRANCH" 2>/dev/null | cut -f1 | head -n 1)"
if [ -z "$REMOTE_SHA" ]; then
  REMOTE_SHA="$(git ls-remote "$REPO" HEAD 2>/dev/null | cut -f1 | head -n 1)"
fi
if [ -z "$REMOTE_SHA" ]; then
  echo "[error] 读取上游 $REPO 最新提交失败"
  exit 1
fi

LAST_SHA=""
if [ -f state/upstream-sha.txt ]; then
  LAST_SHA="$(tr -d '[:space:]' <state/upstream-sha.txt)"
fi
if [ -z "$LAST_SHA" ] && [ -f build-meta.json ]; then
  LAST_SHA="$(jq -r '.upstream_sha // empty' build-meta.json 2>/dev/null || echo "")"
fi

if [ "$LAST_SHA" = "$REMOTE_SHA" ]; then
  CHANGED=false
else
  CHANGED=true
fi

out_kv changed "$CHANGED"
out_kv upstream_sha "$REMOTE_SHA"
out_kv last_sha "${LAST_SHA:-none}"
echo "[ok] 上游 $BRANCH@${REMOTE_SHA:0:8}，上次构建 ${LAST_SHA:0:8}，changed=$CHANGED"