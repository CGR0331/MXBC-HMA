#!/usr/bin/env bash
# Release 只发 KSU/Magisk 模块 zip；管理器 apk、so、dex 属中间产物，留在 out/ 随 Artifacts 留档
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT_DIR="$ROOT/out"
ASSET_DIR="$ROOT/release-assets"

if [ ! -d "$OUT_DIR" ]; then
  echo "[error] out/ 缺失，先跑 scripts/collect-artifacts.sh"
  exit 1
fi

VER="unknown"
if [ -f vendor/version.properties ]; then
  VER="$(sed -n 's/^versionName=//p' vendor/version.properties | head -n 1)"
fi
[ -z "$VER" ] && VER="unknown"

rm -rf "$ASSET_DIR"
mkdir -p "$ASSET_DIR"

count=0
while IFS= read -r f; do
  [ -z "$f" ] && continue
  target="HMA-OSS-UID-v${VER}.zip"
  cp -a "$f" "$ASSET_DIR/$target"
  count=$((count + 1))
  echo "[ok] Release 资源: $target  <-  $f"
done < <(find "$OUT_DIR" -type f -name "*.zip" | sort)

if [ "$count" -eq 0 ]; then
  echo "[error] out/ 里没有模块 zip，检查「打包 Magisk 模块 zip」步骤"
  exit 1
fi

echo "[ok] 发布资源就绪：$count 个模块包"
echo "[info] 管理器 apk / so / dex 留在 out/，随 Artifacts 留档"