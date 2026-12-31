#!/usr/bin/env bash
# 为 vendor/ 建立（或刷新）临时 git 快照仓库，供 git apply --3way 与 git diff 使用
# git dir 放在仓库根目录的 .vendor-git，vendor/ 内部保持纯净镜像
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ ! -d vendor ]; then
  echo "[error] vendor/ 缺失，先跑 scripts/sync-upstream.sh"
  exit 1
fi

GITDIR="$ROOT/.vendor-git"
rm -rf "$GITDIR"
mkdir -p "$GITDIR"

export GIT_DIR="$GITDIR"
export GIT_WORK_TREE="$ROOT/vendor"

git init -q
git config user.name mxbc-patch
git config user.email mxbc-patch@local
git config core.autocrlf false
git add -A
git commit -q -m "vendor snapshot" --allow-empty

echo "[ok] vendor 快照已建立: ${GITDIR}"