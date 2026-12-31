#!/usr/bin/env bash
# 在打好补丁的 vendor/ 里执行构建命令
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

[ -d vendor ] || {
  echo "[error] vendor/ 缺失，先跑 scripts/sync-upstream.sh"
  exit 1
}

CMD="$(jq -r '.build_command // empty' upstream.json)"
if [ -z "$CMD" ]; then
  CMD="make -j$(nproc)"
fi

echo "[info] 构建命令: $CMD"
cd vendor
bash -c "$CMD"
echo "[ok] 构建完成"