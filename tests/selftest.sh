#!/usr/bin/env bash
# 本地自测：用假上游验证 sync → patch → build → artifacts → 上游漂移 → 冲突 全链路
# 用法: bash tests/selftest.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
UP="$WORK/upstream"
REPO="$WORK/MXBC"
FAIL=0

cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

ok() { echo "  [PASS] $*"; }
bad() {
  echo "  [FAIL] $*"
  FAIL=$((FAIL + 1))
}

mkdir -p "$UP/src" "$UP/lib"
cd "$UP"
git init -q -b main
git config user.name up
git config user.email up@local
cat >src/app.sh <<'EOF'
#!/bin/sh
echo "upstream v1"
EOF
cat >lib/util.sh <<'EOF'
util_v1() { echo "util"; }
EOF
cat >Makefile <<'EOF'
all:
	mkdir -p dist
	cp src/app.sh dist/app.sh
	cp lib/util.sh dist/util.sh
	chmod +x dist/app.sh dist/util.sh
EOF
echo "demo upstream" >README.md
git add -A && git commit -q -m "upstream v1"

mkdir -p "$REPO"
tar -C "$ROOT" --exclude=.git --exclude=.vendor-git --exclude=out -cf - . | tar -C "$REPO" -xf -
cd "$REPO"
jq '.repo="'"$UP"'" | .build_command="make"' upstream.json >u.tmp && mv u.tmp upstream.json

echo "=== 1. sync + 基线 ==="
bash scripts/sync-upstream.sh >sync.log 2>&1 || bad "sync 失败"
grep -q "changed=true" sync.log && ok "首次 sync changed=true" || bad "changed 标记异常"
[ -f vendor/.upstream-sha ] && ok "写入 .upstream-sha" || bad "缺少 .upstream-sha"
bash scripts/apply-patches.sh >apply0.log 2>&1 && ok "空 series 下 apply 正常" || bad "空 series apply 异常"

echo "=== 2. make-patch 导出补丁 ==="
printf '#!/bin/sh\necho "upstream v1 + MXBC patch"\necho "patched extra"\n' >vendor/src/app.sh
bash scripts/make-patch.sh 0001-rebrand >mp.log 2>&1 || bad "make-patch 失败"
[ -s patches/0001-rebrand.patch ] && ok "补丁已生成" || bad "补丁为空"
grep -q "patched extra" patches/0001-rebrand.patch && ok "补丁内容正确" || bad "补丁内容异常"
[ -f patches/base/src/app.sh ] && ok "基线快照已保存" || bad "基线快照缺失"
grep -q "src/app.sh" patches/base/manifest && ok "manifest 记录文件" || bad "manifest 缺失"
printf '%s\n' "0001-rebrand.patch" >>patches/series

echo "=== 3. 复位重跑 + 构建 + 产物 ==="
bash scripts/sync-upstream.sh >/dev/null 2>&1
bash scripts/apply-patches.sh >apply1.log 2>&1 || bad "apply 失败"
grep -q "共应用 1 个" apply1.log && ok "补丁应用成功" || bad "补丁未应用"
bash scripts/build.sh >build.log 2>&1 || bad "构建失败"
bash scripts/collect-artifacts.sh >collect.log 2>&1 || bad "收产物失败"
grep -q "MXBC patch" out/dist/app.sh 2>/dev/null && ok "产物含补丁内容" || bad "产物缺补丁内容"
[ -f out/dist/util.sh ] && ok "多文件产物齐全" || bad "产物缺 util.sh"

echo "=== 4. 幂等重跑 ==="
bash scripts/sync-upstream.sh >/dev/null 2>&1
bash scripts/apply-patches.sh >apply2.log 2>&1 || bad "二次 apply 失败"
bash scripts/build.sh >/dev/null 2>&1
bash scripts/collect-artifacts.sh >/dev/null 2>&1
grep -q "patched extra" out/dist/app.sh 2>/dev/null && ok "二次产物一致" || bad "二次产物异常"

echo "=== 5. 上游漂移自动合并 ==="
cd "$UP"
printf '#!/bin/sh\necho "upstream v1"\necho "upstream line added later"\n' >src/app.sh
echo "util_v2 line" >>lib/util.sh
git add -A && git commit -q -m "upstream v2"
cd "$REPO"
bash scripts/sync-upstream.sh >sync2.log 2>&1
grep -q "changed=true" sync2.log && ok "上游更新被识别" || bad "上游更新未识别"
bash scripts/apply-patches.sh >apply3.log 2>&1 || bad "上游漂移后 apply 失败"
grep -q "upstream line added later" vendor/src/app.sh && ok "上游新内容保留" || bad "上游新内容丢失"
grep -q "patched extra" vendor/src/app.sh && ok "补丁内容保留" || bad "补丁内容丢失"
bash scripts/build.sh >/dev/null 2>&1 && bash scripts/collect-artifacts.sh >/dev/null 2>&1
grep -q "upstream line added later" out/dist/app.sh && ok "产物含上游新内容" || bad "产物缺上游新内容"
grep -q "patched extra" out/dist/app.sh && ok "产物含补丁内容" || bad "产物缺补丁内容"

echo "=== 6. 同行冲突必须失败并提示 ==="
cd "$UP"
printf '#!/bin/sh\necho "upstream v1 CHANGED BY UPSTREAM"\necho "upstream line added later"\n' >src/app.sh
git add -A && git commit -q -m "upstream conflicting change"
cd "$REPO"
bash scripts/sync-upstream.sh >/dev/null 2>&1
bash scripts/apply-patches.sh >apply4.log 2>&1
RC=$?
[ "$RC" -ne 0 ] && ok "冲突时退出码非零 ($RC)" || bad "冲突时退出码为 0"
grep -q "补丁冲突" apply4.log && ok "冲突提示输出" || bad "缺少冲突提示"
grep -q "CHANGED BY UPSTREAM" vendor/src/app.sh && ok "上游内容保留在工作树" || bad "工作树状态异常"

echo "=== 7. 构建记录 ==="
UPSTREAM_SHA=$(cat vendor/.upstream-sha 2>/dev/null || echo none)
GITHUB_RUN_NUMBER=42 UPSTREAM_SHA="$UPSTREAM_SHA" bash scripts/record-build.sh >rec.log 2>&1 || bad "record-build 失败"
jq -e '.run_number=="42"' build-meta.json >/dev/null 2>&1 && ok "build-meta.json 正确" || bad "build-meta.json 异常"
grep -q "| 42 |" CHANGELOG.md && ok "CHANGELOG 记录构建号" || bad "CHANGELOG 缺失记录"

echo
echo "失败项: $FAIL"
exit $([ "$FAIL" -eq 0 ] && echo 0 || echo 1)