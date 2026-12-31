#!/usr/bin/env bash
# 一键把本仓库推到 GitHub（远端仓库按需自动创建）
#
# 用法:
#   UPSTREAM_URL=https://github.com/OWNER/REPO.git \
#   GH_OWNER=你的用户名 \
#   GH_TOKEN=ghp_xxxx \
#   [VISIBILITY=private|public] [REPO_NAME=MXBC] \
#   bash bootstrap.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

UPSTREAM_URL="${UPSTREAM_URL:-}"
GH_OWNER="${GH_OWNER:-}"
GH_TOKEN="${GH_TOKEN:-}"
VISIBILITY="${VISIBILITY:-private}"
REPO_NAME="${REPO_NAME:-MXBC}"

if [ -z "$UPSTREAM_URL" ] || [ -z "$GH_OWNER" ] || [ -z "$GH_TOKEN" ]; then
  cat <<'EOF'
[error] 缺少必要变量。正确调用方式：

  UPSTREAM_URL=https://github.com/OWNER/REPO.git \
  GH_OWNER=你的用户名 \
  GH_TOKEN=ghp_xxxx \
  bash bootstrap.sh

可选：VISIBILITY=public  REPO_NAME=MXBC
EOF
  exit 1
fi

command -v git >/dev/null || { echo "[error] git 缺失"; exit 1; }
command -v jq >/dev/null || { echo "[error] jq 缺失"; exit 1; }

echo "[1/5] 写入上游配置"
jq --arg r "$UPSTREAM_URL" '.repo = $r' upstream.json >upstream.json.tmp
mv upstream.json.tmp upstream.json
jq -e '.repo != ""' upstream.json >/dev/null

echo "[2/5] 初始化本地 git"
if [ ! -d .git ]; then
  git init -q -b main
fi
chmod +x scripts/*.sh
git config user.name >/dev/null 2>&1 || git config user.name "mxbc-bot"
git config user.email >/dev/null 2>&1 || git config user.email "mxbc-bot@users.noreply.github.com"
git add -A
git diff --cached --quiet || git commit -q -m "init: upstream sync + patch overlay + build pipeline"

echo "[3/5] 检查远端仓库 $GH_OWNER/$REPO_NAME"
API="https://api.github.com/repos/$GH_OWNER/$REPO_NAME"
CODE="$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $GH_TOKEN" \
  -H "Accept: application/vnd.github+json" "$API")"

if [ "$CODE" = "404" ]; then
  echo "[3/5] 创建远端仓库"
  BODY="$(jq -n --arg n "$REPO_NAME" --argjson p "$([ "$VISIBILITY" = "public" ] && echo false || echo true)" \
    '{name:$n, private:$p, auto_init:false}')"
  curl -sS -X POST -H "Authorization: Bearer $GH_TOKEN" \
    -H "Accept: application/vnd.github+json" \
    https://api.github.com/user/repos -d "$BODY" >/dev/null
elif [ "$CODE" = "200" ]; then
  echo "[3/5] 远端仓库已存在，直接复用"
else
  echo "[error] 远端仓库探测失败，HTTP $CODE"
  exit 1
fi

echo "[4/5] 配置 remote"
REMOTE="https://x-access-token:$GH_TOKEN@github.com/$GH_OWNER/$REPO_NAME.git"
if git remote get-url origin >/dev/null 2>&1; then
  git remote set-url origin "$REMOTE"
else
  git remote add origin "$REMOTE"
fi
git branch -M main

echo "[5/5] 推送"
git push -u origin main --force

echo
echo "[ok] 仓库地址: https://github.com/$GH_OWNER/$REPO_NAME"
echo "[ok] Actions 已就绪：Sync Upstream（每 6 小时）+ Build With Patches（push 触发）"
echo "[next] 去 Settings > Actions > General 确认 Workflow permissions 为 Read and write"