# patches/

这里存你相对上游仓库的所有改动，**唯一**的改动来源就是本目录的补丁文件。

## 目录结构

| 路径 | 说明 |
|---|---|
| `*.patch` | unified diff，相对上游仓库根路径 |
| `series` | 应用顺序，一行一个文件名，`#` 开头为注释 |
| `base/` | 补丁基线快照（原版文件内容），供 `git apply --3way` 使用 |
| `base/manifest` | 基线快照文件清单 |

## 规则

1. 补丁一律由 `scripts/make-patch.sh` 生成，保证 `base/` 快照同步更新。
2. 文件名 `NNNN-描述.patch`，四位数字递增。
3. 生效顺序写进 `series`，先基础后特性。

## 新增补丁

```bash
bash scripts/sync-upstream.sh          # 1) 拉上游
bash scripts/apply-patches.sh          # 2) 套用现有补丁，形成当前基线
# 3) 在 vendor/ 里改文件
bash scripts/make-patch.sh 0002-fix-xxx  # 4) 导出补丁 + 刷新 base/
echo "0002-fix-xxx.patch" >> patches/series   # 5) 登记
```

## 上游更新后补丁冲突怎么办

三级策略（`--3way` → `-C1` → `patch --fuzz=3`）会吸收绝大多数上游漂移。三级全失败时 CI 红灯并列出冲突文件，处理方式：

```bash
bash scripts/sync-upstream.sh
bash scripts/apply-patches.sh          # 让冲突暴露出来
# 进 vendor/ 手工合并（保留 <<<<<<< 两侧正确内容）
cd vendor && GIT_DIR=../.vendor-git GIT_WORK_TREE=. git diff > ../patches/0002-fix-xxx.patch
cd .. && bash scripts/make-patch.sh 0002-fix-xxx   # 刷新 base/
```

`series` 里的顺序保持原样，直接覆盖同名补丁即可。