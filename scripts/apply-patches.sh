#!/usr/bin/env bash
# 把 patches/series 里登记的补丁按顺序打到 vendor/ 上
# 三级策略：git apply --3way（可自动化解上游漂移）→ git apply -C1 → patch --fuzz=3
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SERIES="$ROOT/patches/series"
VENDOR="$ROOT/vendor"
GITDIR="$ROOT/.vendor-git"
BASEDIR="$ROOT/patches/base"

if [ ! -d "$VENDOR" ]; then
  echo "[error] vendor/ 缺失，先跑 scripts/sync-upstream.sh"
  exit 1
fi

if [ ! -f "$SERIES" ]; then
  echo "[info] 无 patches/series，跳过打补丁"
  exit 0
fi

# 1) 建立 vendor 基线快照（供 git apply --3way 做三方合并）
bash "$ROOT/scripts/vendor-snapshot.sh" >/dev/null
export GIT_DIR="$GITDIR"
export GIT_WORK_TREE="$VENDOR"
cd "$VENDOR"

# 2) 把补丁基线文件内容重新写进对象库，保证上游漂移后 --3way 能找到 preimage blob
if [ -f "$BASEDIR/manifest" ]; then
  while IFS= read -r rel; do
    [ -z "$rel" ] && continue
    [ -f "$BASEDIR/$rel" ] || continue
    git hash-object -w "$BASEDIR/$rel" >/dev/null
  done <"$BASEDIR/manifest"
  echo "[info] 已注入补丁基线对象：$(wc -l <"$BASEDIR/manifest") 个文件"
fi

materialize() {
  git diff --cached --name-only -z | xargs -0 -r git checkout-index -f --
}

commit_step() {
  git add -A
  git commit -q --allow-empty -m "apply $1"
}

rollback() {
  git reset --hard -q HEAD
  git clean -fdq
}

has_unmerged() {
  git ls-files -u | head -1 | grep -q .
}

applied=0
fail_count=0
failed_list=""

while IFS= read -r raw || [ -n "$raw" ]; do
  line="${raw%%#*}"
  line="$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  [ -z "$line" ] && continue
  p="$ROOT/patches/$line"
  if [ ! -f "$p" ]; then
    echo "[error] series 指向的补丁缺失: $p"
    exit 1
  fi
  echo ">>> apply $line"
  : >"$GITDIR/apply.err"

  # 一级：三方合并
  if git apply --3way --whitespace=nowarn "$p" 2>"$GITDIR/apply.err"; then
    materialize
    commit_step "$line"
    applied=$((applied + 1))
    continue
  fi
  rollback

  # 二级：缩小上下文
  if git apply -C1 --whitespace=nowarn "$p" 2>>"$GITDIR/apply.err"; then
    commit_step "$line"
    applied=$((applied + 1))
    echo "[warn] $line 以缩小上下文方式应用（三级中二级）"
    continue
  fi
  rollback

  # 三级：patch 工具允许上下文 fuzz
  if command -v patch >/dev/null 2>&1 &&
    patch -p1 --forward --fuzz=3 --no-backup-if-mismatch <"$p" >>"$GITDIR/apply.err" 2>&1; then
    commit_step "$line"
    applied=$((applied + 1))
    echo "[warn] $line 以 patch --fuzz=3 方式应用，建议复核该补丁涉及的文件"
    continue
  fi
  rollback

  # 全失败：重放 --3way 留下冲突标记供人工定位
  cat "$GITDIR/apply.err" >&2
  echo "[error] $line 三级策略全部失败"
  git apply --3way --whitespace=nowarn "$p" 2>/dev/null || true
  materialize 2>/dev/null || true
  while IFS= read -r cf; do
    [ -z "$cf" ] && continue
    git checkout --conflict=merge -- "$cf" 2>/dev/null || true
  done < <(git diff --name-only --diff-filter=U 2>/dev/null || true)
  has_unmerged || echo "[warn] 无 unmerged 条目，冲突可能在上下文层面"

  fail_count=$((fail_count + 1))
  failed_list="$failed_list $line"
done <"$SERIES"

unset GIT_DIR GIT_WORK_TREE

if [ "$fail_count" -gt 0 ]; then
  echo "[error] 有 $fail_count 个补丁冲突（未能应用）:$failed_list"
  echo "[error] 冲突文件清单:"
  grep -rl '^<<<<<<<' "$VENDOR" 2>/dev/null | sed 's/^/  - /' || echo "  (无 <<<<<<< 标记，请看上面的 apply 报错)"
  echo "[hint] 后续补丁依赖本次结果，冲突未解决前先修当前补丁"
  echo "[hint] 修法: 进入 vendor/ 手工合并 → 重新导出同名补丁 → 重跑 apply-patches"
  echo "[hint] 导出: cd vendor && GIT_DIR=$GITDIR GIT_WORK_TREE=$VENDOR git diff > ../patches/<name>.patch"
  exit 1
fi

echo "[ok] 打补丁完成，共应用 $applied 个"