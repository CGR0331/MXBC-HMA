#!/usr/bin/env bash
# 扫描 vendor/ 生成 upstream-map.md：语言构成、构建系统、入口、版本号、候选改点
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VENDOR="$ROOT/vendor"
OUT="$ROOT/upstream-map.md"

if [ ! -d "$VENDOR" ]; then
  echo "[error] vendor/ 缺失，先跑 scripts/sync-upstream.sh"
  exit 1
fi

python3 - "$VENDOR" "$OUT" <<'PY'
import collections
import json
import os
import re
import sys

vendor, out_path = sys.argv[1], sys.argv[2]
EXCLUDE_DIRS = {".git", "node_modules", "dist", "build", "target", "vendor", "__pycache__", ".venv"}
MAX_LIST = 40

files = []
for dirpath, dirnames, filenames in os.walk(vendor):
    dirnames[:] = [d for d in dirnames if d not in EXCLUDE_DIRS]
    for fn in filenames:
        full = os.path.join(dirpath, fn)
        rel = os.path.relpath(full, vendor)
        try:
            size = os.path.getsize(full)
        except OSError:
            size = 0
        files.append((rel, size))

total_size = sum(s for _, s in files)
ext_counter = collections.Counter(os.path.splitext(f)[1].lower() or "(no ext)" for f, _ in files)
top_dirs = collections.Counter(f.split(os.sep)[0] if os.sep in f else "." for f, _ in files)

BUILD_FILES = [
    "Makefile", "makefile", "GNUmakefile", "CMakeLists.txt", "meson.build",
    "package.json", "pnpm-lock.yaml", "yarn.lock", "package-lock.json",
    "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", "Pipfile",
    "go.mod", "go.sum", "Cargo.toml", "Cargo.lock",
    "pom.xml", "build.gradle", "build.gradle.kts", "settings.gradle",
    "Dockerfile", "docker-compose.yml", "build.sh", "setup.sh",
    "webpack.config.js", "vite.config.ts", "tsconfig.json", "babel.config.js",
]

found_build = [b for b in BUILD_FILES if os.path.exists(os.path.join(vendor, b))]
json_files = [f for f, _ in files if os.path.basename(f) in BUILD_FILES and f not in found_build]
found_build.extend(sorted(json_files)[:20])

ENTRY_HINTS = [
    "main.py", "app.py", "__main__.py", "cli.py", "index.js", "index.ts",
    "src/main.c", "src/main.cpp", "src/main.rs", "src/main.go", "cmd",
    "main.go", "app.js", "server.js", "src/index.js", "src/index.ts",
    "src/app.ts", "src/main.ts", "lib/main.js",
]
entries = [e for e in ENTRY_HINTS if os.path.exists(os.path.join(vendor, e))]
# 包入口与可执行模块
for rel, _ in files:
    base = os.path.basename(rel)
    if base in ("__main__.py", "main.go", "main.rs") or re.match(
        r"^(src/)?[A-Za-z0-9_]+/__init__\.py$", rel
    ):
        entries.append(rel)
entries = sorted(dict.fromkeys(entries))[:20]

CONFIG_EXT = {".yml", ".yaml", ".toml", ".ini", ".conf", ".properties", ".env", ".cfg"}
configs = [f for f, _ in files
           if os.path.splitext(f)[1].lower() in CONFIG_EXT or os.path.basename(f).startswith(".env")]
configs = sorted(configs)[:MAX_LIST]

version_files = [f for f, _ in files if re.match(r"^(version|VERSION|VERSION\.txt)$", os.path.basename(f))]
version_files = sorted(version_files)[:10]

pkg_info = ""
for p in ("package.json",):
    fp = os.path.join(vendor, p)
    if os.path.exists(fp):
        try:
            data = json.load(open(fp, encoding="utf-8"))
            pkg_info = (
                f"- package.json: name=`{data.get('name','?')}` "
                f"version=`{data.get('version','?')}` "
                f"scripts=`{list((data.get('scripts') or {}).keys())}` "
                f"main=`{data.get('main','-')}` bin=`{data.get('bin','-')}`"
            )
        except Exception as exc:  # noqa: BLE001
            pkg_info = f"- package.json 解析异常: {exc}"

todo_hits = []
todo_re = re.compile(r"\b(TODO|FIXME|HACK|XXX)\b")
for rel, _ in files:
    if len(todo_hits) >= 20:
        break
    fp = os.path.join(vendor, rel)
    if os.path.getsize(fp) > 500_000:
        continue
    try:
        with open(fp, encoding="utf-8", errors="ignore") as fh:
            for i, line in enumerate(fh, 1):
                if todo_re.search(line):
                    todo_hits.append((rel, i, line.strip()[:120]))
                    if len(todo_hits) >= 20:
                        break
    except OSError:
        continue

def tree_lines(root, depth=2):
    lines = []
    for name in sorted(os.listdir(root)):
        if name in EXCLUDE_DIRS:
            continue
        p = os.path.join(root, name)
        if os.path.isdir(p):
            lines.append(f"{name}/")
            if depth > 1:
                for sub in sorted(os.listdir(p))[:15]:
                    if sub in EXCLUDE_DIRS:
                        continue
                    lines.append(f"  {sub}")
            if len(lines) > 60:
                break
        else:
            lines.append(name)
    return lines[:60]

lines = []
lines.append("# 上游仓库地图（自动生成）\n")
lines.append(f"- 文件总数: {len(files)}")
lines.append(f"- 总体积: {total_size / 1024:.1f} KiB\n")

lines.append("## 语言构成\n")
for ext, cnt in ext_counter.most_common(12):
    lines.append(f"- `{ext}`: {cnt}")
lines.append("")

lines.append("## 顶层结构\n")
lines.append("```")
lines.extend(tree_lines(vendor))
lines.append("```\n")

lines.append("## 构建/包管理文件\n")
lines.append("\n".join(f"- `{b}`" for b in found_build) if found_build else "- 未识别到常见构建文件")
lines.append("")
if pkg_info:
    lines.append(pkg_info)
    lines.append("")

lines.append("## 入口候选\n")
lines.append("\n".join(f"- `{e}`" for e in entries) if entries else "- 未识别到常见入口文件名")
lines.append("")

lines.append("## 配置文件\n")
lines.append("\n".join(f"- `{c}`" for c in configs) if configs else "- 未发现配置类文件")
lines.append("")

lines.append("## 版本号文件\n")
lines.append("\n".join(f"- `{v}`" for v in version_files) if version_files else "- 未发现独立 VERSION 文件")
lines.append("")

lines.append("## 候选改点（TODO/FIXME，最多 20 条）\n")
if todo_hits:
    for rel, ln, text in todo_hits:
        lines.append(f"- `{rel}:{ln}` {text}")
else:
    lines.append("- 未扫描到 TODO/FIXME 标记")
lines.append("")

lines.append("## 高频改动位置建议\n")
lines.append("- 改默认配置/端口/常量：优先看 `## 配置文件` 与入口文件的常量区")
lines.append("- 改功能逻辑：从 `## 入口候选` 进，按调用链找实现文件")
lines.append("- 改版本号：看 `## 版本号文件` 与 package.json / pyproject.toml / Cargo.toml 的 version 字段")
lines.append("- 改构建方式：看 `## 构建/包管理文件` 与 `upstream.json` 的 build_command")
lines.append("- 加新文件：直接放进 vendor/ 对应目录，make-patch 会把它写进补丁")

with open(out_path, "w", encoding="utf-8") as fh:
    fh.write("\n".join(lines) + "\n")

print(f"[ok] 已生成 upstream-map.md：{len(files)} 个文件，构建文件 {len(found_build)} 个，入口 {len(entries)} 个")
PY