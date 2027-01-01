#!/usr/bin/env bash
# 生成 Release 说明：上游版本信息 + 本仓库相对上游的改动（补丁 + 构建期改造）
# + 本次构建实测自检 + 产物 sha256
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

# ---- 本次构建实测自检（数据全部来自 vendor/ 实际内容） ----
NEW_PKG="$(grep -oE 'appPackageName = "[^"]+"' vendor/build.gradle.kts 2>/dev/null | head -n 1 | sed -E 's/.*"(.*)"/\1/' || true)"
[ -n "$NEW_PKG" ] || NEW_PKG="(未知)"
MOD_NAME="$(sed -n 's/^name=//p' vendor/publication/module-template/module.prop 2>/dev/null | head -n 1)"
MOD_AUTHOR="$(sed -n 's/^author=//p' vendor/publication/module-template/module.prop 2>/dev/null | head -n 1)"
MOD_ENTRY="$(sed -n 's/^entrypoint=//p' vendor/publication/module-template/module.prop 2>/dev/null | head -n 1)"
MOD_UPDATE="$(sed -n 's/^updateJson=//p' vendor/publication/module-template/module.prop 2>/dev/null | head -n 1)"
OLD_PKG="org.frknkrc44.hma_oss"
OLD_PKG_LEFT="$(grep -rl -- "$OLD_PKG" vendor --include='*.kt' --include='*.java' --include='*.xml' --include='*.kts' --include='*.sh' --include='*.prop' --include='*.py' 2>/dev/null | wc -l | tr -d ' ' || true)"
SIGN_ZH="$(grep -o 'name="about_fork_description">[^<]*' vendor/app/src/main/res/values-zh-rCN/strings.xml 2>/dev/null | sed 's/.*>//' || true)"

case "$STRIP_MODE" in
  "只清 Java 层（R8）" | "只清 Java 层(R8)" | r8) STRIP_MODE_CN="只清 Java 层（R8）" ;;
  "Java + 原生层（推荐）" | "Java + 原生层(推荐)" | r8+native) STRIP_MODE_CN="Java + 原生层（推荐）" ;;
  "全清：Java + 原生 + 源码" | "全清:Java + 原生 + 源码" | all+source) STRIP_MODE_CN="全清：Java + 原生 + 源码" ;;
  *) STRIP_MODE_CN="$STRIP_MODE" ;;
esac

{
  echo "# 隐藏应用（HMA-OSS UID）v${UP_VER}"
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
  echo "| 去日志模式 | ${STRIP_MODE_CN} |"
  echo
  echo "## 本次构建生效的改造（实测自检）"
  echo
  echo "| 项目 | 值 |"
  echo "|---|---|"
  echo "| 应用包名 | \`${NEW_PKG}\` |"
  echo "| 模块名 | ${MOD_NAME:-（未知）} |"
  echo "| 作者 | ${MOD_AUTHOR:-（未知）} |"
  echo "| Zygisk 入口 | \`${MOD_ENTRY:-（未知）}\` |"
  echo "| 更新检查地址 | ${MOD_UPDATE:-（未知）} |"
  echo "| 旧包名残留文件数 | ${OLD_PKG_LEFT} |"
  echo "| 关于页署名（简体） | ${SIGN_ZH:-（未知）} |"
  echo "| 补丁 | ${PATCH_COUNT} 个，涉及 ${FILE_COUNT} 个文件 |"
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
      sum="$(sha256sum "$f" | cut -d' ' -f1)"
      echo "- \`$(basename "$f")\` (${size})"
      echo "  - sha256 \`${sum}\`"
    done
  else
    echo "- 产物将在构建完成后附在本 Release 的资源里"
  fi
  echo
  echo "## 触发方式"
  echo
  echo "- 每天 UTC 16:00（北京 00:00）自动比对上游 master 最新 commit，有更新就自动构建并发布"
  echo "- 手动触发（可勾「上游无更新也强制构建」）"
  echo "- 推送命中 \`patches/**\`、\`scripts/**\`、\`upstream.json\` 或工作流文件也会自动构建"
  echo
  echo "## 刷入方式"
  echo
  echo "- 下载本 Release 的模块 zip，在 Magisk / KernelSU / APatch 的模块安装里选它刷入"
  echo "- 模块自带管理器 APK（应用名「隐藏应用」，包名 \`${NEW_PKG}\`），刷入过程中自动安装"
  echo "- 管理器 APK 与 arm64-v8a.so 属模块内部组件，已经打进 zip，单独下载省去"
} >"$OUT"

echo "[ok] Release 说明已生成: $OUT（补丁 ${PATCH_COUNT} 个，文件 ${FILE_COUNT} 个，包名 ${NEW_PKG}，旧包名残留 ${OLD_PKG_LEFT}）"