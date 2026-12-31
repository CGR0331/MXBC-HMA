#!/usr/bin/env bash
# 把 out/ 里的构建产物整理成可直接发 Releases 的资源文件（带版本与短 sha 命名）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT_DIR="$ROOT/out"
ASSET_DIR="$ROOT/release-assets"

if [ ! -d "$OUT_DIR" ]; then
  echo "[error] out/ 缺失，先跑 scripts/collect-artifacts.sh"
  exit 1
fi

SHA="${UPSTREAM_SHA:-}"
if [ -z "$SHA" ]; then
  SHA="$(cat vendor/.upstream-sha 2>/dev/null || echo unknown)"
fi
SHORT="$(printf '%s' "$SHA" | cut -c1-8)"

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
  base="$(basename "$f")"
  case "$base" in
    *.apk)
      case "$f" in
        *zygote*) target="HMA-OSS-UID-zygote-${VER}-${SHORT}.apk" ;;
        *) target="HMA-OSS-UID-manager-${VER}-${SHORT}.apk" ;;
      esac
      ;;
    *.so) target="HMA-OSS-UID-arm64-v8a-${VER}-${SHORT}.so" ;;
    *.zip) target="HMA-OSS-UID-v${VER}-${SHORT}.zip" ;;
    *) target="HMA-OSS-UID-${VER}-${SHORT}-${base}" ;;
  esac
  cp -a "$f" "$ASSET_DIR/$target"
  count=$((count + 1))
  echo "[ok] $target  <-  $f"
done < <(find "$OUT_DIR" -type f \( -name "*.apk" -o -name "*.so" -o -name "*.zip" \) | sort)

if [ "$count" -eq 0 ]; then
  echo "[error] out/ 里没有 apk 或 so 产物"
  exit 1
fi

echo "[ok] 已整理 $count 个发布资源到 release-assets/"