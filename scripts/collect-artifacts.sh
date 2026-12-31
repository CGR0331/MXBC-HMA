#!/usr/bin/env bash
# 按 artifact_globs 收集产物到 out/
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

shopt -s globstar nullglob

OUT="$ROOT/out"
rm -rf "$OUT"
mkdir -p "$OUT"

count=0
while IFS= read -r g; do
  [ -z "$g" ] && continue
  for f in $ROOT/vendor/$g; do
    [ -e "$f" ] || continue
    rel="${f#"$ROOT/vendor/"}"
    mkdir -p "$OUT/$(dirname "$rel")"
    cp -a "$f" "$OUT/$rel"
    count=$((count + 1))
  done
done < <(jq -r '.artifact_globs[]?' upstream.json)

if [ "$count" -eq 0 ]; then
  echo "[error] artifact_globs 未命中任何文件，请检查 upstream.json 的 artifact_globs"
  exit 1
fi

echo "[ok] 收集到 $count 个产物:"
find "$OUT" -type f -printf '  - %p (%s bytes)\n'