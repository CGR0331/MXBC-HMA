#!/usr/bin/env bash
# 把本次构建信息写进 build-meta.json 与 CHANGELOG.md
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SHA="${UPSTREAM_SHA:-}"
if [ -z "$SHA" ]; then
  SHA="$(cat vendor/.upstream-sha 2>/dev/null || echo unknown)"
fi
RUN="${GITHUB_RUN_NUMBER:-local}"

DIGEST=""
if [ -d out ]; then
  DIGEST="$(cd out && find . -type f -print0 | sort -z | xargs -0 -r sha256sum | sha256sum | cut -d' ' -f1)"
fi

jq -n \
  --arg sha "$SHA" \
  --arg run "$RUN" \
  --arg digest "$DIGEST" \
  --arg ts "$(date -u +%FT%TZ)" \
  --arg repo "${GITHUB_REPOSITORY:-}" \
  --arg actor "${GITHUB_ACTOR:-local}" \
  '{upstream_sha:$sha, run_number:$run, artifact_digest:$digest, built_at:$ts, repository:$repo, actor:$actor}' \
  >build-meta.json

if [ ! -f CHANGELOG.md ]; then
  printf '# MXBC 构建记录\n\n| 时间 | 上游 commit | 构建号 | 产物摘要 |\n|---|---|---|---|\n' >CHANGELOG.md
fi

if ! grep -q '^| 时间 | 上游 commit' CHANGELOG.md; then
  printf '\n| 时间 | 上游 commit | 构建号 | 产物摘要 |\n|---|---|---|---|\n' >>CHANGELOG.md
fi

mkdir -p state
printf '%s\n' "$SHA" >state/upstream-sha.txt

printf '| %s | %s | %s | %s |\n' \
  "$(date -u +%FT%TZ)" "${SHA:0:12}" "$RUN" "${DIGEST:0:12}" >>CHANGELOG.md

echo "[ok] 构建记录已写入 build-meta.json / CHANGELOG.md"