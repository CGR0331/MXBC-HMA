#!/usr/bin/env bash
# 构建期改「关于」页文案与维护者署名
#
# 只动这几处，其它一律不碰：
#   1) about_fork_description 里的「由 qiulai22 维护」-> 「由蜜雪冰陈维护」
#      （繁中、英文同步，避免三个语种各写各的）
#   2) AboutFragment 开发者列表里 qiulai22 那一条
#      显示名 -> 蜜雪冰陈，主页链接 -> https://github.com/CGR0331
#      角色描述仍是「HMA-OSS UID 维护者」
# 幂等：重复执行结果一致。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VENDOR="$ROOT/vendor"
[ -d "$VENDOR" ] || {
  echo "[error] vendor/ 缺失，先跑 scripts/sync-upstream.sh"
  exit 1
}

python3 - "$VENDOR" <<'PY'
import os
import sys

vendor = sys.argv[1]
NAME_ZH = os.environ.get("HMA_MAINTAINER_ZH", "蜜雪冰陈")
NAME_TW = os.environ.get("HMA_MAINTAINER_TW", "蜜雪冰陳")
NAME_EN = os.environ.get("HMA_MAINTAINER_EN", "MiXueBingChen")
HOMEPAGE = os.environ.get("HMA_MAINTAINER_URL", "https://github.com/CGR0331")

changed = []


def edit(rel, pairs, must_one=True):
    path = os.path.join(vendor, rel)
    if not os.path.isfile(path):
        print(f"[warn] 缺少文件: {rel}")
        return
    text = open(path, encoding="utf-8").read()
    before = text
    for old, new in pairs:
        if old in text:
            text = text.replace(old, new)
    if text != before:
        open(path, "w", encoding="utf-8", newline="").write(text)
        changed.append(rel)


# 1) 关于页正文：三个语种的维护者署名
edit("app/src/main/res/values-zh-rCN/strings.xml", [
    ("由 qiulai22 维护", f"由{NAME_ZH}维护"),
    ("由 qiulai22维护", f"由{NAME_ZH}维护"),
])
edit("app/src/main/res/values-zh-rTW/strings.xml", [
    ("並由 qiulai22 維護", f"並由{NAME_TW}維護"),
    ("由 qiulai22 維護", f"由{NAME_TW}維護"),
])
edit("app/src/main/res/values/strings.xml", [
    ("is maintained by qiulai22", f"is maintained by {NAME_EN}"),
])

# 2) 开发者条目：显示名与主页
edit("app/src/main/java/com/ycyy/app/ui/fragment/AboutFragment.kt", [
    ('"qiulai22"', f'"{NAME_ZH}"'),
    ('"https://github.com/qiulai22"', f'"{HOMEPAGE}"'),
])
# 若包名还没改，这条路径也认一下（脚本可单独执行）
edit("app/src/main/java/org/frknkrc44/hma_oss/ui/fragment/AboutFragment.kt", [
    ('"qiulai22"', f'"{NAME_ZH}"'),
    ('"https://github.com/qiulai22"', f'"{HOMEPAGE}"'),
])

# 3) 全仓库角本里指向本仓库的地址统一到 MXBC-HMA（老名字指向已改名，会 404）
#    覆盖 UPDATE_CHECK_URL、关于页 GitHub 链接、module.prop 的 updateJson 等
import re as _re

REPO_OLD = _re.compile(r"CGR0331/MXBC(?!-HMA)")

for base, dirs, files in os.walk(vendor):
    dirs[:] = [d for d in dirs if d not in {".git", "build", ".gradle", ".idea"}]
    for name in files:
        if os.path.splitext(name)[1].lower() in {".png", ".jpg", ".webp", ".so", ".apk", ".jar", ".dex"}:
            continue
        path = os.path.join(base, name)
        try:
            raw = open(path, "rb").read()
        except OSError:
            continue
        if b"CGR0331/MXBC" not in raw:
            continue
        text = raw.decode("utf-8", errors="surrogateescape")
        new = REPO_OLD.sub("CGR0331/MXBC-HMA", text)
        if new != text:
            open(path, "w", encoding="utf-8", errors="surrogateescape", newline="").write(new)
            changed.append(os.path.relpath(path, vendor))

print(f"[ok] 文案改动文件 {len(changed)} 个: {', '.join(sorted(set(changed))) or '（无变化）'}")

# 复核：只看 about_fork_description 那一行（about_dev_qiulai22 是资源键名，保留）
failed = False
for rel, name in (
    ("app/src/main/res/values-zh-rCN/strings.xml", NAME_ZH),
    ("app/src/main/res/values-zh-rTW/strings.xml", NAME_TW),
    ("app/src/main/res/values/strings.xml", NAME_EN),
):
    path = os.path.join(vendor, rel)
    if not os.path.isfile(path):
        continue
    line = [
        ln for ln in open(path, encoding="utf-8")
        if 'name="about_fork_description"' in ln
    ]
    if not line:
        print(f"[warn] {rel}: 没找到 about_fork_description")
        continue
    body = line[0]
    if "qiulai22" in body:
        print(f"[error] {rel}: 正文仍写着 qiulai22")
        failed = True
    elif name not in body:
        print(f"[error] {rel}: 正文里没有 {name}")
        failed = True
    else:
        print(f"[ok] {rel}: 正文署名已改为 {name}")

# 开发者条目复核（取实际存在的那份）
for rel in (
    "app/src/main/java/com/ycyy/app/ui/fragment/AboutFragment.kt",
    "app/src/main/java/org/frknkrc44/hma_oss/ui/fragment/AboutFragment.kt",
):
    path = os.path.join(vendor, rel)
    if not os.path.isfile(path):
        continue
    text = open(path, encoding="utf-8").read()
    if f'"{NAME_ZH}"' in text and HOMEPAGE in text:
        print(f"[ok] {rel}: 开发者条目已换成 {NAME_ZH}")
    else:
        print(f"[error] {rel}: 开发者条目未替换到位")
        failed = True

if failed:
    sys.exit(1)
PY

echo "[ok] 文案改造完成"