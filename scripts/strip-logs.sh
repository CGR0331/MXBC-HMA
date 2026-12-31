#!/usr/bin/env bash
# 去日志处理：Java/Kotlin 侧走 R8 规则抹除，native 侧把 LOGE/LOGI 宏改成空实现。
#
# 用法:
#   bash scripts/strip-logs.sh            # 默认 r8+native
#   bash scripts/strip-logs.sh r8         # 只注入 R8 规则（Kotlin/Java 日志）
#   bash scripts/strip-logs.sh r8+native  # R8 规则 + native 宏静音
#   bash scripts/strip-logs.sh all+source # 上面的基础上再做源码行级剔除
#
# 幂等：重复执行结果一致；处理只发生在 vendor/ 工作树，构建结束后不提交。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VENDOR="$ROOT/vendor"
MODE="${1:-r8+native}"

if [ ! -d "$VENDOR" ]; then
  echo "[error] vendor/ 缺失，先跑 scripts/sync-upstream.sh"
  exit 1
fi

case "$MODE" in
  r8) WANT_R8=1 WANT_NATIVE=0 WANT_SOURCE=0 ;;
  native) WANT_R8=0 WANT_NATIVE=1 WANT_SOURCE=0 ;;
  r8+native | both) WANT_R8=1 WANT_NATIVE=1 WANT_SOURCE=0 ;;
  all | r8+native+source | all+source | source) WANT_R8=1 WANT_NATIVE=1 WANT_SOURCE=1 ;;
  *)
    echo "[error] 未知模式: $MODE（可选 r8 / native / r8+native / all+source）"
    exit 1
    ;;
esac

WANT_R8="$WANT_R8" WANT_NATIVE="$WANT_NATIVE" WANT_SOURCE="$WANT_SOURCE" \
  python3 - "$VENDOR" <<'PY'
import os
import re
import sys

vendor = sys.argv[1]
want_r8 = os.environ.get("WANT_R8") == "1"
want_native = os.environ.get("WANT_NATIVE") == "1"
want_source = os.environ.get("WANT_SOURCE") == "1"

BEGIN = "# >>> MXBC strip-logs >>>"
END = "# <<< MXBC strip-logs <<<"

RULES = """# >>> MXBC strip-logs >>>
# R8 会把下面这些调用整条删除，release 变体 minify 已开启时生效
-assumenosideeffects class android.util.Log {
    public static *** v(...);
    public static *** d(...);
    public static *** i(...);
    public static *** w(...);
    public static *** e(...);
    public static *** wtf(...);
    public static *** println(...);
    public static *** isLoggable(...);
}
-assumenosideeffects class java.io.PrintStream {
    public void println(...);
    public void print(...);
    public void printf(...);
}
# <<< MXBC strip-logs <<<
"""

SKIP_DIRS = {"build", ".git", ".gradle", ".idea", "node_modules", "tests", "duck_stubs", "stubs"}


def walk_targets(suffixes):
    result = []
    for dirpath, dirnames, filenames in os.walk(vendor):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for fn in filenames:
            if any(fn.endswith(s) for s in suffixes):
                result.append(os.path.join(dirpath, fn))
    return result


if want_r8:
    targets = [p for p in walk_targets(("proguard-rules.pro",)) if os.path.basename(p) == "proguard-rules.pro"]
    if not targets:
        print("[warn] 未找到 proguard-rules.pro，跳过 R8 规则注入")
    for path in targets:
        text = ""
        if os.path.exists(path):
            with open(path, encoding="utf-8", errors="ignore") as fh:
                text = fh.read()
        text = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", "", text, flags=re.S)
        if text and not text.endswith("\n"):
            text += "\n"
        text += "\n" + RULES
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
    print(f"[ok] R8 去日志规则注入模块数: {len(targets)}")

if want_native:
    headers = [p for p in walk_targets((".hpp", ".h")) if os.path.basename(p) in ("logger.hpp", "log.h", "logging.hpp")]
    patched = 0
    for path in headers:
        with open(path, encoding="utf-8", errors="ignore") as fh:
            text = fh.read()
        if "__android_log_print" not in text:
            continue
        original = text
        # 只静音普通日志宏，保留 fatal 宏（避免改变异常终止行为）
        for name in ("LOGE", "LOGI", "LOGW", "LOGD", "LOGV"):
            text = re.sub(
                r"#define\s+" + name + r"\(\.\.\.\)\s*__android_log_print\([^\n]*?\)\s*\n",
                "#define " + name + "(...)\n",
                text,
            )
            text = re.sub(
                r"#define\s+" + name + r"\(\.\.\.\)\s*__android_log_print\([^\n]*\)",
                "#define " + name + "(...)",
                text,
            )
        if text != original:
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(text)
            patched += 1
            print(f"[ok] native 日志宏已静音: {os.path.relpath(path, vendor)}")
    if patched == 0:
        print("[info] 未发现可静音的 native 日志宏（可能上游已无日志宏）")

if want_source:
    LOG_CALL = re.compile(r"^\s*(?:android\.util\.)?Log\s*\.\s*(?:v|d|i|w|e|wtf|println)\s*\(")
    removed = 0
    for path in walk_targets((".kt", ".java")):
        if os.path.getsize(path) > 2_000_000:
            continue
        try:
            with open(path, encoding="utf-8", errors="ignore") as fh:
                lines = fh.readlines()
        except OSError:
            continue
        kept = [ln for ln in lines if not LOG_CALL.match(ln)]
        if len(kept) != len(lines):
            removed += len(lines) - len(kept)
            with open(path, "w", encoding="utf-8") as fh:
                fh.writelines(kept)
    print(f"[ok] 源码行级剔除：删除 {removed} 行 Log 调用")

print("[ok] 去日志处理结束")
PY

echo "[ok] 去日志完成（模式: $MODE）"