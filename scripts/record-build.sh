#!/usr/bin/env bash
# 把本次构建信息写进 build-meta.json 与 CHANGELOG.md
# 记录粒度到「这次到底改了什么」：包名、模块身份、补丁数、去日志档位、维护者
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

# 本次构建的关键事实，全部从 vendor/ 实取
NEW_PKG="$(grep -oE 'appPackageName = "[^"]+"' vendor/build.gradle.kts 2>/dev/null | head -n 1 | sed -E 's/.*"(.*)"/\1/' || true)"
[ -n "$NEW_PKG" ] || NEW_PKG="unknown"
MOD_NAME="$(sed -n 's/^name=//p' vendor/publication/module-template/module.prop 2>/dev/null | head -n 1)"
MOD_AUTHOR="$(sed -n 's/^author=//p' vendor/publication/module-template/module.prop 2>/dev/null | head -n 1)"
MOD_ENTRY="$(sed -n 's/^entrypoint=//p' vendor/publication/module-template/module.prop 2>/dev/null | head -n 1)"
PATCH_N="$(sed -e 's/#.*//' patches/series 2>/dev/null | sed '/^[[:space:]]*$/d' | wc -l | tr -d ' ')"

jq -n \
  --arg sha "$SHA" \
  --arg run "$RUN" \
  --arg digest "$DIGEST" \
  --arg ts "$(date -u +%FT%TZ)" \
  --arg repo "${GITHUB_REPOSITORY:-}" \
  --arg actor "${GITHUB_ACTOR:-local}" \
  --arg pkg "$NEW_PKG" \
  --arg mod "$MOD_NAME" \
  --arg author "$MOD_AUTHOR" \
  --arg entry "$MOD_ENTRY" \
  --arg patches "$PATCH_N" \
  --arg strip "${STRIP_MODE:-r8+native}" \
  '{upstream_sha:$sha, run_number:$run, artifact_digest:$digest, built_at:$ts, repository:$repo, actor:$actor,
    package_name:$pkg, module_name:$mod, module_author:$author, module_entrypoint:$entry,
    patches:$patches, strip_mode:$strip}' \
  >build-meta.json

SUMMARY="补丁${PATCH_N} · 包名 ${NEW_PKG} · 模块「${MOD_NAME:-?}」· 作者 ${MOD_AUTHOR:-?} · 入口 ${MOD_ENTRY:-?} · 去日志 ${STRIP_MODE:-r8+native}"

if [ ! -f CHANGELOG.md ]; then
  printf '# MXBC 构建记录\n\n| 时间 | 上游 commit | 构建号 | 改动摘要 | 产物摘要 |\n|---|---|---|---|---|\n' >CHANGELOG.md
fi

# 老表是 4 列，换了新表头就另起一张表，历史行不动
if ! grep -q '改动摘要' CHANGELOG.md; then
  printf '\n| 时间 | 上游 commit | 构建号 | 改动摘要 | 产物摘要 |\n|---|---|---|---|---|\n' >>CHANGELOG.md
fi

mkdir -p state
printf '%s\n' "$SHA" >state/upstream-sha.txt

printf '| %s | %s | %s | %s | %s |\n' \
  "$(date -u +%FT%TZ)" "${SHA:0:12}" "$RUN" "$SUMMARY" "${DIGEST:0:12}" >>CHANGELOG.md

echo "[ok] 构建记录已写入 build-meta.json / CHANGELOG.md"
echo "[ok] 摘要: $SUMMARY"