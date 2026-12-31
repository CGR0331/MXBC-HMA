#!/usr/bin/env bash
# 版本号对齐「上游已经发布的 Release」，绕过上游 master 上待发布的开发版本号
# 输出 kv：upstream_release_tag / upstream_version / upstream_version_code
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

out_kv() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    printf '%s=%s\n' "$1" "$2" >>"$GITHUB_OUTPUT"
  fi
  printf '[kv] %s=%s\n' "$1" "$2"
}

REPO="$(jq -r '.repo // empty' upstream.json)"
[ -n "$REPO" ] || { echo "[error] upstream.json 缺少 repo"; exit 1; }
SLUG="$(printf '%s' "$REPO" | sed -E 's#^.*github\.com/##; s#\.git$##; s#/+$##')"
echo "[info] 上游仓库: $SLUG"

AUTH=()
if [ -n "${GITHUB_TOKEN:-}" ]; then
  AUTH=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
fi

REL_JSON="$(curl -sS --max-time 30 "${AUTH[@]}" -H 'Accept: application/vnd.github+json' \
  "https://api.github.com/repos/${SLUG}/releases/latest")" || REL_JSON=""

TAG="$(printf '%s' "$REL_JSON" | jq -r '.tag_name // empty' 2>/dev/null || true)"
if [ -z "$TAG" ]; then
  echo "[error] 读取上游最新 Release 失败"
  exit 1
fi

VER="$(printf '%s' "$TAG" | sed -E 's/^[vV]?([0-9]+(\.[0-9]+)*).*/\1/')"
ZIP_URL="$(printf '%s' "$REL_JSON" | jq -r '[.assets[]? | select(.name | endswith(".zip"))][0].browser_download_url // empty' 2>/dev/null || true)"

CODE=""
if [ -n "$ZIP_URL" ]; then
  TMP="$(mktemp -d)"
  if curl -sSL --max-time 180 -o "$TMP/u.zip" "$ZIP_URL"; then
    CODE="$(python3 - "$TMP/u.zip" <<'PY'
import sys
import zipfile

try:
    with zipfile.ZipFile(sys.argv[1]) as zf:
        text = zf.read('module.prop').decode('utf-8', 'ignore')
    for line in text.splitlines():
        if line.startswith('versionCode='):
            print(line.split('=', 1)[1].strip())
            break
except Exception:
    pass
PY
)"
  fi
  rm -rf "$TMP"
fi

if [ -z "$CODE" ]; then
  CODE="$(sed -n 's/^versionCode=//p' vendor/version.properties 2>/dev/null | head -n 1)"
  [ -n "$CODE" ] || CODE="1000000"
  echo "[warn] Release 里取不到 versionCode，回落到 version.properties 的 $CODE"
fi

if [ -n "${GITHUB_ENV:-}" ]; then
  {
    echo "UPSTREAM_RELEASE_TAG=$TAG"
    echo "UPSTREAM_VERSION=$VER"
    echo "UPSTREAM_VERSION_CODE=$CODE"
  } >>"$GITHUB_ENV"
fi

out_kv upstream_release_tag "$TAG"
out_kv upstream_version "$VER"
out_kv upstream_version_code "$CODE"

if [ -f vendor/version.properties ]; then
  BUILD_NUM="$(sed -n 's/^buildNumber=//p' vendor/version.properties | head -n 1)"
  printf 'versionName=%s\nversionCode=%s\nbuildNumber=%s\n' "$VER" "$CODE" "${BUILD_NUM:-0}" \
    > vendor/version.properties
  echo "[ok] vendor/version.properties 已对齐上游发布版本:"
  cat vendor/version.properties
fi
