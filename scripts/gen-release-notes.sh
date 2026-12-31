#!/usr/bin/env bash
# 生成 Release 说明：上游版本信息 + 本仓库相对上游的改动清单 + 补丁明细 + 产物
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT="${1:-release-notes.md}"
STRIP_MODE="${STRIP_MODE:-r8+native}"
SHA="${UPSTREAM_SHA:-}"
if [ -z "$SHA" ]; then
  SHA="$(cat vendor/.upstream-sha 2>/dev/null || echo unknown)"
fi

UP_REPO="$(jq -r '.repo // "unknown"' upstream.json)"
UP_BRANCH="$(jq -r '.branch // "unknown"' upstream.json)"

UP_VER="unknown"
UP_CODE="unknown"
if [ -f vendor/version.properties ]; then
  UP_VER="$(sed -n 's/^versionName=//p' vendor/version.properties | head -n 1)"
  UP_CODE="$(sed -n 's/^versionCode=//p' vendor/version.properties | head -n 1)"
fi

PATCH_COUNT=0
FILE_COUNT=0
PATCH_LIST=""

if [ -f patches/series ]; then
  while IFS= read -r raw || [ -n "$raw" ]; do
    line="${raw%%#*}"
    line="$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    [ -z "$line" ] && continue
    p="patches/$line"
    [ -f "$p" ] || continue
    PATCH_COUNT=$((PATCH_COUNT + 1))
    n="$(grep -c '^diff --git' "$p" || true)"
    FILE_COUNT=$((FILE_COUNT + n))
    PATCH_LIST="$PATCH_LIST| \`$line\` | $n 个文件 |$'\n'"
  done <patches/series
fi

{
  echo "# HMA-OSS 去日志构建 v${UP_VER}"
  echo
  echo "## 上游信息"
  echo
  echo "| 项目 | 值 |"
  echo "|---|---|"
  echo "| 上游仓库 | ${UP_REPO} |"
  echo "| 上游分支 | ${UP_BRANCH} |"
  echo "| 上游提交 | \`${SHA}\` |"
  echo "| 上游发布版 | ${UPSTREAM_RELEASE_TAG:-unknown} |"
  echo "| 上游版本名 | ${UP_VER} |"
  echo "| 上游 versionCode | ${UP_CODE} |"
  echo "| 构建时间 | $(date -u +%FT%TZ) |"
  echo "| 去日志模式 | ${STRIP_MODE} |"
  echo
  echo "## 本仓库相对上游的修改"
  echo
  if [ -f patches/CHANGES.md ]; then
    sed -e '1{/^# /d}' -e '2{/^$/d}' patches/CHANGES.md
  else
    echo "（未提供 patches/CHANGES.md）"
  fi
  echo
  echo "## 补丁明细"
  echo
  echo "共 ${PATCH_COUNT} 个补丁，涉及 ${FILE_COUNT} 个文件。"
  echo
  echo "| 补丁 | 影响范围 |"
  echo "|---|---|"
  printf '%s' "$PATCH_LIST"
  echo
  echo "## 构建产物"
  echo
  if [ -d release-assets ] && [ -n "$(ls -A release-assets 2>/dev/null)" ]; then
    for f in release-assets/*; do
      [ -f "$f" ] || continue
      size="$(du -h "$f" | cut -f1)"
      echo "- \`$(basename "$f")\` (${size})"
    done
  else
    echo "- 产物将在构建完成后附在本 Release 的资源里"
  fi
  echo
  echo "## 刷入方式"
  echo
  echo "- 下载本 Release 的模块 zip，在 Magisk / KernelSU / APatch 的模块安装里选它刷入"
  echo "- 模块自带管理器 APK（应用名「隐藏应用」），刷入过程中自动安装"
  echo "- 管理器 APK 与 arm64-v8a.so 属模块内部组件，已经打进 zip，单独下载省去"
} >"$OUT"

echo "[ok] Release 说明已生成: $OUT（补丁 ${PATCH_COUNT} 个，文件 ${FILE_COUNT} 个）"