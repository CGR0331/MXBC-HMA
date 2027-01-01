# MXBC — HMA 去日志构建仓库

仓库里只放**补丁**与**构建流程**，上游源码一律在构建时现场拉取，产物在 Actions 里下载。
上游：`https://github.com/qiulai22/hma-oss-uid`（分支 `master`）

## 设计

```text
本仓库                 构建时                          产物
├── upstream.json  ──►  git clone 上游（浅克隆+子模块） ──► 模块 zip
├── patches/*.patch ─►  按 series 顺序打补丁
├── patches/base/   ─►  补丁基线（三方合并用）
├── scripts/        ─►  同步 / 打补丁 / 去日志 / 编译 / 收产物 / 记录
└── .github/workflows
```

`vendor/` 是**构建期临时目录**，已写进 `.gitignore`，永远不进仓库。

## 两条工作流

| 工作流 | 触发 | 作用 |
|---|---|---|
| **HMA-OSS去掉日志构建**（`.github/workflows/hma-build.yml`） | 仅手动 `workflow_dispatch` | 比对上游最新 commit → 拉源码、打补丁、改包名与署名、去日志、编译、发 Releases |

## 构建期改造（都在 vendor/ 里做，不进仓库）

| 步骤 | 脚本 | 内容 |
|---|---|---|
| 套用补丁 | `scripts/apply-patches.sh` | 按 `patches/series` 顺序应用 |
| 改包名 | `scripts/rename-package.sh` | `org.frknkrc44.hma_oss` → `com.ycyy.app`，含源码目录迁移、Manifest、navigation 图、strings、`module.prop` 的 entrypoint、`action.sh` 的 PKG/ACTIVITY、proguard 规则与 assets 脚本；改完复核旧包名 0 处 |
| 改署名 | `scripts/apply-branding.sh` | 关于页正文维护者 → 蜜雪冰陈；开发者列表里 qiulai22 那条的显示名与主页换成当前维护者 |
| 去日志 | `scripts/strip-logs.sh` | R8 规则 + native 宏静音 |

单条工作流内含两个 job：

1. `检查上游更新`：`scripts/check-upstream.sh` 用 `git ls-remote` 比对 `state/upstream-sha.txt`；手动触发时可勾选「上游无更新也强制构建」。
2. `去日志编译并发布`：拉上游 → 打补丁 → 去日志 → 编译 → 产物发 **Releases**（tag `v<版本>-<短sha>`）+ 同时传 Artifacts。

版本号规则：构建时读上游**已发布的 Release**（`releases/latest`），用它的版本名与 versionCode 覆盖构建版本；上游 master 上待发布的开发号只作参考。

Release 资源（只发模块包）：

- `HMA-OSS-UID-v<版本>.zip` —— Magisk / KernelSU / APatch 模块，内含 `module.prop`、`customize.sh`、`customize.d/`、`classes.dex`、`manager.apk`（应用名「隐藏应用」）、`zygisk/arm64-v8a.so`、`migration/`

管理器 apk、zygote apk、so 属中间产物，随 Actions 的 Artifacts 留档，刷模块时模块自带。

Release 说明由 `scripts/gen-release-notes.sh` 生成：上游仓库/分支/提交/版本号、**本仓库相对上游的修改清单**（`patches/CHANGES.md`）、补丁明细表、产物列表。

## 当前补丁

| 补丁 | 内容 |
|---|---|
| `patches/0001-hide-app-and-remove-logs.patch` | APK 名改「隐藏应用」；首页状态行固定「HMA-OSS UID 正在工作」；日志入口隐藏、日志文件不创建、日志接口停用 |
| `patches/0002-self-update-endpoints.patch` | 模块 `updateJson`、App 更新检查、关于页仓库入口全部指向本仓库 |
| `patches/0003-upstream-version-only.patch` | 模块版本号只取上游原值，拼接 sha 的逻辑移出 |
| `patches/0004-module-identity.patch` | 模块名 `隐藏应用`、作者 `MiXueBingChen` |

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