# MXBC-HMA — 隐藏应用（HMA-OSS UID）构建仓库

仓库里只放**补丁**与**构建流程**，上游源码一律在构建时现场拉取，一行都不进仓库。
上游：`https://github.com/qiulai22/hma-oss-uid`（分支 `master`）

产物是一个 Magisk / KernelSU / APatch 模块 zip：模块名「隐藏应用」，管理器 APK 包名 `com.ycyy.app`。

## 设计

```text
本仓库                    构建时                              产物
├── upstream.json    ──►  git clone 上游（浅克隆+子模块）  ──►  模块 zip
├── patches/series   ──►  按顺序打补丁
├── patches/base/    ──►  补丁基线（三方合并用）
├── scripts/         ──►  同步 / 打补丁 / 改包名 / 改署名 / 去日志 / 编译 / 打包 / 记录
└── .github/workflows
```

`vendor/` 是构建期临时目录，写在 `.gitignore` 里，永远不进仓库。

## 触发方式

| 入口 | 条件 | 行为 |
|---|---|---|
| 定时 | 每天 UTC 16:00（北京 00:00） | `check-upstream.sh` 比对上游 master 最新 commit，**有更新就自动构建并发布**，无更新直接跳过 |
| 手动 | `workflow_dispatch` | 可勾「上游无更新也强制构建」，可切换去日志档位 |
| 推送 | 命中 `patches/**`、`scripts/**`、`upstream.json`、工作流文件 | 直接构建 |

## 构建链路（顺序不能换）

```text
1  检出本仓库
2  设置 JDK 21
3  拉取上游源码        scripts/sync-upstream.sh        vendor/ + .upstream-sha
4  校验上游代码
5  对齐上游发布版本    scripts/resolve-upstream-version.sh
6  套用补丁            scripts/apply-patches.sh        0001..0004
7  改包名              scripts/rename-package.sh       org.frknkrc44.hma_oss -> com.ycyy.app
8  改关于页署名        scripts/apply-branding.sh       正文 / 开发者条目 / 仓库地址
9  去日志              scripts/strip-logs.sh           R8 + native
10 选 NDK / 补 SDK / 生成 keystore / 写 local.properties / Gradle 缓存
11 编译                scripts/build.sh                native + :zygote + :app + 迁移 helper
12 打包模块 zip        publication/package_module.py
13 收产物 / 整理资源 / 生成 Release 说明 / 生成 update.json
14 上传 Artifacts + 发布 Releases
15 写构建记录          scripts/record-build.sh         build-meta.json / CHANGELOG.md
16 回推上游标记                                          state/upstream-sha.txt 等
```

第 6～9 步是「本仓库的改动全部注入」的阶段，顺序很重要：补丁先落，改名再扫，
署名最后校正地址，去日志在源码已定型后处理。

## 每次构建到底改了什么（详细清单见 `patches/CHANGES.md`）

### 补丁（`patches/`）

| 补丁 | 内容 |
|---|---|
| `0001-hide-app-and-remove-logs.patch` | 应用名改「隐藏应用」；首页状态行固定「HMA-OSS UID 正在工作」，不再显示拦截次数；首页日志卡片与设置页日志分组隐藏；`Logcat` 不输出、`HMAService` 不建 `log/`、不写 `runtime.log`/`old.log`、`readFD(LOG)` 直接抛 `log disabled` |
| `0002-self-update-endpoints.patch` | `updateJson`、App 自更新检查、关于页 GitHub 入口全部指向本仓库（仓库改名后由第 8 步校正） |
| `0003-upstream-version-only.patch` | 版本号只取上游已发布 Release，去掉 `-<短sha>` 后缀 |
| `0004-module-identity.patch` | 模块 `name=隐藏应用`、`author=MiXueBingChen` |

### 构建期改造（`scripts/`，只作用于 `vendor/`）

**改包名 —— `rename-package.sh`**

```text
org.frknkrc44.hma_oss  ->  com.ycyy.app

覆盖：build.gradle.kts 的 appPackageName、app/zygote 的 java 源码目录、
      AndroidManifest（包名 / activity / DYNAMIC_RECEIVER 权限）、
      navigation 图 13 处 fragment 全限定名、strings 三语种、settings.xml、
      layout、themes_overlay、module.prop 的 entrypoint、
      action.sh 的 PKG 与 ACTIVITY、zygote assets/manager.sh 7 处、
      proguard 规则、manager-migration 的 PACKAGE 与 HMA_MM_PKG、uid-native 测试脚本

改完自带复核：旧包名残留必须 0，五处关键点逐个抽查，缺一条直接红
```

**改署名与地址 —— `apply-branding.sh`**

```text
关于页正文（简 / 繁 / 英）  由 qiulai22 维护  ->  由蜜雪冰陈维护
开发者列表那条             qiulai22 / github.com/qiulai22
                          ->  蜜雪冰陈 / github.com/CGR0331
                          角色描述仍写「HMA-OSS UID 维护者」
全仓库指向本仓库的地址      CGR0331/MXBC -> CGR0331/MXBC-HMA（更新检查、关于页、updateJson）
```

**去日志 —— `strip-logs.sh`**

```text
Java 层   R8 -assumenosideeffects 整条删除 Log.v/d/i/w/e（release minify 已开）
原生层    LOGD/LOGI/LOGW/LOGE/LOGV 宏改空实现，LOGF 保留作 fatal
全清档位  再加源码行级剔除
```

## 每次构建留下的记录

| 文件 | 内容 |
|---|---|
| `build-meta.json` | upstream_sha、run_number、artifact_digest、built_at、repository、actor，**外加** package_name、module_name、module_author、module_entrypoint、patches、strip_mode |
| `CHANGELOG.md` | 每次构建一行：时间 / 上游 commit / 构建号 / **改动摘要**（补丁数·包名·模块名·作者·入口·去日志档位）/ 产物摘要 |
| `update.json` | 给模块管理器用的更新信息，`zipUrl` 指向本 Release |
| `state/upstream-sha.txt` | 上次构建的上游 commit，供每日轮检比对 |
| Release 说明 | `gen-release-notes.sh` 生成，含上游信息、**实测自检表**（包名/模块名/作者/入口/更新地址/旧包名残留数/署名/补丁数）、完整改动清单、补丁明细、产物 sha256、触发方式、刷入方式 |

## 产物

```text
HMA-OSS-UID-v<版本>.zip    Magisk / KSU / APatch 模块
  module.prop              name=隐藏应用 / author=MiXueBingChen
                           entrypoint=com.ycyy.app.zygote.ZygoteEntry
  customize.sh / customize.d/*
  classes.dex              迁移 helper
  action.sh
  manager.apk              包名 com.ycyy.app
  zyogisk/arm64-v8a.so
  migration/
```

管理器 apk、zygote apk、`arm64-v8a.so` 在 Artifacts 里留档，刷模块时模块自带。

## 补丁三级应用策略

1. `git apply --3way` —— 用 `patches/base/` 注入的 preimage blob 做三方合并，吸收上游在别处的漂移。
2. `git apply -C1` —— 缩小上下文，处理 hunk 偏移。
3. `patch --fuzz=3` —— 允许上下文 fuzz，打 `[warn]`。

三级全失败 = 真冲突（上游改了补丁要改的同一行），job 红灯并列出冲突文件与 `<<<<<<<`。

## 本地操作

```bash
bash scripts/sync-upstream.sh          # 拉上游到 vendor/（含子模块）
bash scripts/apply-patches.sh          # 按 series 打补丁
bash scripts/rename-package.sh         # 改包名（可单独跑，幂等）
bash scripts/apply-branding.sh         # 改署名与仓库地址（幂等）
bash scripts/strip-logs.sh "Java + 原生层（推荐）"
bash scripts/build.sh                  # 需要 Android SDK / NDK
bash scripts/collect-artifacts.sh      # 收产物到 out/
bash scripts/gen-release-notes.sh      # 生成 Release 说明
bash scripts/record-build.sh           # 写 build-meta.json / CHANGELOG.md / state
bash scripts/check-upstream.sh         # 只比对上游最新 commit
bash tests/selftest.sh                 # 假上游全链路自测
```

`rename-package.sh` 与 `apply-branding.sh` 都是幂等的，重复跑结果一致，可单独调。

## 加需求的标准流程

```bash
bash scripts/sync-upstream.sh && bash scripts/apply-patches.sh
# 在 vendor/ 里改文件
bash scripts/make-patch.sh 0005-描述
echo "0005-描述.patch" >> patches/series
# 改完记得把说明补进 patches/CHANGES.md，Release 说明会原样带出去
git add patches && git commit -m "patch: 0005-描述" && git push   # 推送即自动构建
```

批量、机械的改动（换包名、换署名、换地址）走脚本，别做成补丁——上游一动就冲突；
定点、语义清楚的改动才做成补丁。