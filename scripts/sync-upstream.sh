#!/usr/bin/env bash
# 把上游仓库同步成 vendor/ 镜像，并输出 changed / upstream_sha 给 CI
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

out_kv() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    printf '%s=%s\n' "$1" "$2" >>"$GITHUB_OUTPUT"
  fi
  printf '[kv] %s=%s\n' "$1" "$2"
}

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "[error] 缺少命令: $1"
    exit 1
  }
}

need git
need jq
need rsync

[ -f upstream.json ] || {
  echo "[error] 缺少 upstream.json"
  exit 1
}

REPO="$(jq -r '.repo // empty' upstream.json)"
BRANCH="$(jq -r '.branch // "main"' upstream.json)"

if [ -z "$REPO" ]; then
  echo "[error] upstream.json 的 repo 字段留空，请先填入上游仓库地址"
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 上游带子模块（如 Android 的 version catalog 仓库）时递归拉取，否则构建会缺依赖目录
SUBMODULE_ARGS=()
if [ "$(jq -r '.submodules // false' upstream.json)" = "true" ]; then
  SUBMODULE_ARGS=(--recurse-submodules --shallow-submodules)
  echo "[info] 递归拉取子模块"
fi

echo "[info] 克隆上游 $REPO ($BRANCH)"
if ! git clone --depth 1 --branch "$BRANCH" "${SUBMODULE_ARGS[@]}" "$REPO" "$TMP/up" >/dev/null 2>&1; then
  echo "[warn] $BRANCH 分支拉取失败，回退到默认分支"
  git clone --depth 1 "${SUBMODULE_ARGS[@]}" "$REPO" "$TMP/up" >/dev/null 2>&1 || {
    echo "[error] 上游仓库克隆失败: $REPO"
    exit 1
  }
fi

SHA="$(git -C "$TMP/up" rev-parse HEAD)"
OLD="$(cat vendor/.upstream-sha 2>/dev/null || echo "")"

mkdir -p vendor
# 排除 .git（含子模块里的 gitdir 指针文件），其余内容全量镜像
rsync -a --delete --exclude '.git' "$TMP/up/" vendor/
printf '%s\n' "$SHA" >vendor/.upstream-sha

if [ "$OLD" = "$SHA" ]; then
  CHANGED=false
else
  CHANGED=true
fi

# 刷新快照，之后可随时用 git diff 导出补丁
bash "$ROOT/scripts/vendor-snapshot.sh" >/dev/null

out_kv changed "$CHANGED"
out_kv upstream_sha "$SHA"
echo "[ok] 上游镜像 $BRANCH@${SHA:0:8} (changed=$CHANGED)"