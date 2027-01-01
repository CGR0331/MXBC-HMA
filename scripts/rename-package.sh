#!/usr/bin/env bash
# 构建期把上游包名整体改成 com.ycyy.app
#
# 上游保持原样，本仓库不 vendor 源码；这一步在 vendor/ 工作树里做，
# 位置在「套用补丁」之后、「去日志」之前，重复执行结果一致。
#
# 改的东西：
#   1) 源码目录 app/src/main/java/org/frknkrc44/hma_oss  ->  .../com/ycyy/app
#      zygote 同理（zygote 的 namespace 是 包名 + ".zygote"）
#   2) 所有文本文件里的 org.frknkrc44.hma_oss  ->  com.ycyy.app
#      org/frknkrc44/hma_oss                 ->  com/ycyy/app
#      （含 AndroidManifest、navigation 图、strings.xml、module.prop 的
#        entrypoint、action.sh 的 PKG/ACTIVITY、proguard 规则、assets 脚本）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VENDOR="$ROOT/vendor"
[ -d "$VENDOR" ] || {
  echo "[error] vendor/ 缺失，先跑 scripts/sync-upstream.sh"
  exit 1
}

OLD_TEXT="${HMA_OLD_PACKAGE:-org.frknkrc44.hma_oss}"
NEW_TEXT="${HMA_NEW_PACKAGE:-com.ycyy.app}"
OLD_PATH="${OLD_TEXT//.//}"
NEW_PATH="${NEW_TEXT//.//}"

python3 - "$VENDOR" "$OLD_TEXT" "$NEW_TEXT" "$OLD_PATH" "$NEW_PATH" <<'PY'
import os
import sys

vendor, old_text, new_text, old_path, new_path = sys.argv[1:6]

SKIP_DIRS = {".git", "build", ".gradle", ".idea", "node_modules", ".gitmodules"}
BIN_EXT = {
    ".png", ".jpg", ".jpeg", ".webp", ".gif", ".ico", ".svg", ".ttf", ".otf",
    ".so", ".apk", ".jar", ".aar", ".dex", ".keystore", ".jks", ".zip", ".bin",
    ".mp3", ".mp4", ".wav", ".pdf",
}

moved = []
files_changed = 0
hits = 0


def move_package_dirs():
    """把 org/frknkrc44/hma_oss 目录整体移到 com/ycyy/app"""
    for base, dirs, _files in os.walk(vendor):
        if os.path.basename(base) != "java":
            continue
        src = os.path.join(base, *old_path.split("/"))
        if not os.path.isdir(src):
            continue
        dst = os.path.join(base, *new_path.split("/"))
        os.makedirs(dst, exist_ok=True)
        for name in os.listdir(src):
            s = os.path.join(src, name)
            d = os.path.join(dst, name)
            if os.path.isdir(s):
                # 目标已存在同名子目录时递归合并
                os.makedirs(d, exist_ok=True)
                for sub in os.listdir(s):
                    os.replace(os.path.join(s, sub), os.path.join(d, sub))
                os.rmdir(s)
            else:
                os.replace(s, d)
        # 清掉变空的父层 org/frknkrc44
        parent = os.path.dirname(src)
        try:
            os.rmdir(src)
        except OSError:
            pass
        try:
            if not os.listdir(parent):
                os.rmdir(parent)
        except OSError:
            pass
        moved.append(os.path.relpath(dst, vendor))


def replace_text():
    global files_changed, hits
    for base, dirs, files in os.walk(vendor):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in files:
            if os.path.splitext(name)[1].lower() in BIN_EXT:
                continue
            path = os.path.join(base, name)
            try:
                if os.path.getsize(path) > 8 * 1024 * 1024:
                    continue
                raw = open(path, "rb").read()
            except OSError:
                continue
            if old_text.encode() not in raw and old_path.encode() not in raw:
                continue
            text = raw.decode("utf-8", errors="surrogateescape")
            count = text.count(old_text) + text.count(old_path)
            new = text.replace(old_text, new_text).replace(old_path, new_path)
            open(path, "w", encoding="utf-8", errors="surrogateescape", newline="").write(new)
            files_changed += 1
            hits += count


move_package_dirs()
replace_text()

print(f"[ok] 源码目录迁移 {len(moved)} 处: {', '.join(moved) if moved else '（无待迁移目录）'}")
print(f"[ok] 文本替换 {files_changed} 个文件，命中 {hits} 次")
print(f"[ok] {old_text} -> {new_text}")

# 复核：vendor 里应当再搜不到旧包名
leftover = []
for base, dirs, files in os.walk(vendor):
    dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
    for name in files:
        if os.path.splitext(name)[1].lower() in BIN_EXT:
            continue
        path = os.path.join(base, name)
        try:
            raw = open(path, "rb").read()
        except OSError:
            continue
        if old_text.encode() in raw or old_path.encode() in raw:
            leftover.append(os.path.relpath(path, vendor))

if leftover:
    print(f"[error] 仍有旧包名残留 {len(leftover)} 处:")
    for p in leftover[:20]:
        print("   ", p)
    sys.exit(1)

print("[ok] 复核通过：vendor 内旧包名 0 处")
PY

# 关键点抽查，缺一条就红
check() {
  local file="$1" needle="$2" label="$3"
  if grep -Fq -- "$needle" "$VENDOR/$file"; then
    echo "[ok] $label"
  else
    echo "[error] $label 未命中: $file 里没有 $needle"
    exit 1
  fi
}

check "build.gradle.kts" "com.ycyy.app" "appPackageName 已改"
check "app/src/main/AndroidManifest.xml" "com.ycyy.app" "Manifest 包名已改"
check "publication/module-template/module.prop" "entrypoint=com.ycyy.app.zygote.ZygoteEntry" "Zygisk 入口已改"
check "publication/module-template/action.sh" "PKG=com.ycyy.app" "模块 action 包名已改"
check "zygote/src/main/assets/manager.sh" "com.ycyy.app" "zygote 运行时脚本已改"

echo "[ok] 包名改造完成"