#!/usr/bin/env bash
# 在已打好现有补丁的 vendor/ 上继续改动后，把新增改动导出成补丁，并固化补丁基线
#
# 用法:
#   bash scripts/sync-upstream.sh     # 拉上游
#   bash scripts/apply-patches.sh     # 套用现有补丁（建立基线快照）
#   （在 vendor/ 里改文件）
#   bash scripts/make-patch.sh 0002-my-change
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

NAME="${1:-}"
if [ -z "$NAME" ]; then
  echo "[error] 用法: bash scripts/make-patch.sh 0002-my-change"
  exit 1
fi

VENDOR="$ROOT/vendor"
GITDIR="$ROOT/.vendor-git"

if [ ! -d "$VENDOR" ]; then
  echo "[error] vendor/ 缺失，先跑 scripts/sync-upstream.sh"
  exit 1
fi

if [ ! -d "$GITDIR" ]; then
  echo "[error] 缺少基线快照，先跑 scripts/apply-patches.sh（无补丁时也会建立快照）"
  exit 1
fi

export GIT_DIR="$GITDIR"
export GIT_WORK_TREE="$VENDOR"
cd "$VENDOR"

CHANGED="$(git diff --name-only)"
if [ -z "$CHANGED" ]; then
  echo "[error] vendor/ 相对基线没有改动，先改文件再来导出"
  exit 1
fi

OUT="$ROOT/patches/$NAME.patch"
git diff --binary --no-color >"$OUT"

BASEDIR="$ROOT/patches/base"
MANIFEST="$BASEDIR/manifest"
mkdir -p "$BASEDIR"
: >"$BASEDIR/manifest.tmp"

while IFS= read -r f; do
  [ -z "$f" ] && continue
  mkdir -p "$BASEDIR/$(dirname "$f")"
  if git cat-file -e ":$f" 2>/dev/null; then
    git cat-file blob ":$f" >"$BASEDIR/$f"
  fi
  printf '%s\n' "$f" >>"$BASEDIR/manifest.tmp"
done <<<"$CHANGED"

if [ -f "$MANIFEST" ]; then
  cat "$MANIFEST" "$BASEDIR/manifest.tmp" | sort -u >"$BASEDIR/manifest.new"
else
  sort -u "$BASEDIR/manifest.tmp" >"$BASEDIR/manifest.new"
fi
mv "$BASEDIR/manifest.new" "$MANIFEST"
rm -f "$BASEDIR/manifest.tmp"

echo "[ok] 补丁已导出: patches/$NAME.patch"
echo "[ok] 基线快照已更新: patches/base/（$(wc -l <"$MANIFEST") 个文件）"
echo "[next] 把 $NAME.patch 登记进 patches/series（追加一行）"