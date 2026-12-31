# MXBC — HMA 去日志构建仓库

仓库里只放**补丁**与**构建流程**，上游源码一律在构建时现场拉取，产物在 Actions 里下载。
上游：`https://github.com/qiulai22/hma-oss-uid`（分支 `master`）

## 设计

```text
本仓库                 构建时                          产物
├── upstream.json  ──►  git clone 上游（浅克隆+子模块） ──► APK + so
├── patches/*.patch ─►  按 series 顺序打补丁
├── patches/base/   ─►  补丁基线（三方合并用）
├── scripts/        ─►  同步 / 打补丁 / 去日志 / 编译 / 收产物 / 记录
└── .github/workflows
```

`vendor/` 是**构建期临时目录**，已写进 `.gitignore`，永远不进仓库。

## 两条工作流

| 工作流 | 文件 | 触发 | 作用 |
|---|---|---|---|
| **HMA去掉日志构建** | `.github/workflows/hma-build.yml` | 手动 / `patches/**` `scripts/**` `upstream.json` 推送 / 上游检查调用 | 拉上游 → 打补丁 → 去日志 → 编译 → 上传产物 → 记录 sha |
| 上游更新检查 | `.github/workflows/sync-upstream.yml` | 每 6 小时 + 手动 | 只比对上游最新 commit，与 `state/upstream-sha.txt` 不同就自动调用上面那条 |

产物：Actions run → **Artifacts** → `HMA-STRIPLOGS-<run_number>`
内含 `HMA-OSS-<版本>-release.apk`、`zygote-release.apk`、`arm64-v8a.so`。

## 当前补丁

| 补丁 | 内容 |
|---|---|
| `patches/0001-hide-app-and-remove-logs.patch` | APK 名改「隐藏应用」；首页状态行固定「HMA-OSS UID 正在工作」；日志入口隐藏、日志文件不创建、日志接口停用、native 日志宏静音（构建期） |

想加新需求：改 `vendor/`（构建期目录）→ `scripts/make-patch.sh 0002-描述` → 追加到 `patches/series` → 推送即自动构建。

## 去日志实现

1. **Kotlin/Java**：`Logcat.logWithLevel` 直接返回，任何日志都不进 logcat、不落文件；`HMAService` 的 `addLog`/`clearLogs` 空实现，启动时不再 `mkdirs()` 建 `log/` 目录，`readFD(PARCEL_TYPE_LOG)` 直接拒绝。
2. **native**：`scripts/strip-logs.sh` 把 `LOGE/LOGI/LOGW/LOGD/LOGV` 宏改成空实现（`LOGF` 保留，用于 fatal 中止）。
3. **R8**：向各模块 `proguard-rules.pro` 注入 `-assumenosideeffects` 规则，release 编译期把残留的 `Log.*` 调用整条抹掉。

工作流手动触发时可切 `strip_mode`：`r8` / `r8+native`（默认）/ `all+source`（再加源码行级剔除）。

## 构建命令（`upstream.json`）

```bash
python3 build_uid_native.py \
  && chmod +x gradlew \
  && ./gradlew :zygote:assembleRelease :app:assembleRelease --no-daemon --stacktrace
```

工作流自带：JDK 21、NDK 27 选择、debug keystore 生成、`local.properties`、Gradle 缓存。

## 补丁三级应用策略

1. `git apply --3way` —— 用 `patches/base/` 注入的 preimage blob 做三方合并，自动吸收上游在其它位置的改动。
2. `git apply -C1` —— 缩小上下文，处理 hunk 漂移。
3. `patch --fuzz=3` —— 允许上下文 fuzz，日志打 `[warn]`。

三级全失败 = 真冲突（上游改了补丁要改的同一行），job 红灯并列出冲突文件与 `<<<<<<<` 标记。

## 本地操作

```bash
bash scripts/sync-upstream.sh        # 拉上游到 vendor/（含子模块）
bash scripts/apply-patches.sh        # 按 series 打补丁
bash scripts/scan-upstream.sh        # 生成 upstream-map.md
bash scripts/strip-logs.sh r8+native # 去日志
bash scripts/build.sh                # 执行构建命令
bash scripts/collect-artifacts.sh    # 收产物到 out/
bash scripts/check-upstream.sh       # 只比对上游最新 commit
bash scripts/record-build.sh         # 写 build-meta.json / CHANGELOG.md / state
bash tests/selftest.sh               # 假上游全链路自测
```

## 加需求的标准流程

```bash
bash scripts/sync-upstream.sh && bash scripts/apply-patches.sh
# 改 vendor/ 里的文件
bash scripts/make-patch.sh 0002-描述
echo "0002-描述.patch" >> patches/series
bash scripts/sync-upstream.sh && bash scripts/apply-patches.sh && bash scripts/build.sh && bash scripts/collect-artifacts.sh
git add patches && git commit -m "patch: 0002-描述" && git push   # 自动触发构建
```