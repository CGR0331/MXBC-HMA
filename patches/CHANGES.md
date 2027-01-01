# 相对上游的改动清单

上游仓库：`qiulai22/hma-oss-uid`（分支 `master`）
本仓库只保存补丁与构建流程，上游源码在构建时现场拉取。
改动分两类：**补丁**（`patches/`，定点修改源码）与**构建期改造**（`scripts/`，批量修改）。

## 0001-hide-app-and-remove-logs.patch

### 1. 应用名称
- `app/src/main/res/values/strings.xml`：`app_name` 由 `HMA-OSS UID` 改为 **隐藏应用**

### 2. 主界面状态行
- `app/src/main/java/org/frknkrc44/hma_oss/ui/fragment/HomeFragment.kt`：
  `home_xposed_filter_count` 固定显示 **HMA-OSS UID 正在工作**，不再拼接拦截次数
- `app/src/main/res/values*/strings.xml`（26 个语言）：该文案统一固定为 `HMA-OSS UID 正在工作`

### 3. 日志入口
- `HomeFragment.kt`：首页「日志」卡片永久隐藏（初始隐藏 + 状态刷新处固定 false）
- `app/src/main/res/xml/settings.xml`：设置页「日志」分组入口删除

### 4. 日志系统（不产生、不创建）
- `zygote/.../util/Logcat.kt`：`logWithLevel` 直接返回，任何级别日志都不输出 logcat、不写入文件
- `zygote/.../service/HMAService.kt`：
  - 启动时不再 `mkdirs()` 创建 `log/` 目录
  - 不再创建 `runtime.log` / `old.log`
  - `addLog()` 改为空实现
  - `clearLogs()` 改为空实现
  - `getLogFileLocation()` 返回空字符串
  - `readFD(PARCEL_TYPE_LOG)` 直接抛出 `log disabled`

## 0002-self-update-endpoints.patch

### 5. 更新地址全部指向本仓库
- `publication/module-template/module.prop`：`updateJson` 由 `qiulai22/hma-oss-uid/master/update.json` 改为本仓库 `main/update.json`
- `app/.../data/AppConstants.kt`：`UPDATE_CHECK_URL` 由上游 releases API 改为本仓库 releases API
- `app/.../ui/fragment/AboutFragment.kt`：关于页 GitHub 入口改为本仓库
- 仓库改名后，这三处由 `scripts/apply-branding.sh` 统一校正到当前仓库名 `CGR0331/MXBC-HMA`，避免更新检查 404

### 6. 模块更新数据
- 仓库根 `update.json` 由构建流程自动生成并提交，`zipUrl` 指向本仓库 Release 里的模块 zip，`changelog` 指向对应 Release 页面

## 0003-upstream-version-only.patch

### 7. 版本号只取上游已发布 Release
- `package_uid_payload.py`：去掉 `-<短sha>` 后缀拼接，`versionName` 直接用上游 Release 的版本名
- 效果：上游发 `v1.7-xxxxxxxx` → 本仓库构建出 `v1.7`，不再每次构建都变号

## 0004-module-identity.patch

### 8. 模块身份
- `publication/module-template/module.prop`：`name` 由 `HMA-OSS UID` 改为 **隐藏应用**
- `publication/module-template/module.prop`：`author` 固定为 **MiXueBingChen**

## 构建期改造（`scripts/`，只作用于 `vendor/` 工作树）

### 9. 包名整体换掉 —— `scripts/rename-package.sh`
上游包名 `org.frknkrc44.hma_oss` 换成 `com.ycyy.app`，覆盖：

```text
build.gradle.kts 的 appPackageName
app / zygote 的 java 源码目录（org/frknkrc44/hma_oss -> com/ycyy/app）
AndroidManifest.xml（包名、activity、DYNAMIC_RECEIVER 权限名）
res/navigation/home_nav_graph.xml   13 处 fragment 全限定名
res/values*/strings.xml、res/xml/settings.xml、layout、themes_overlay
zygote 子包                           com.ycyy.app.zygote（applicationId 同）
publication/module-template/module.prop   entrypoint=com.ycyy.app.zygote.ZygoteEntry
publication/module-template/action.sh     PKG / ACTIVITY
zygote/src/main/assets/manager.sh         7 处运行时判断
proguard-rules.pro（app / zygote）        -keep 规则
publication/manager-migration             PACKAGE / HMA_MM_PKG
uid-native/tests/*.py                     测试断言
```

改完脚本自己复核：`vendor` 内旧包名必须 0 处，且 `appPackageName`、Manifest、`entrypoint`、
`action.sh`、`manager.sh` 五处关键点逐个命中，缺一条直接红。

### 10. 署名与仓库地址 —— `scripts/apply-branding.sh`

| 位置 | 上游 | 本仓库 |
|---|---|---|
| `about_fork_description`（简体） | …由 qiulai22 维护。 | …由蜜雪冰陈维护。 |
| `about_fork_description`（繁体） | …並由 qiulai22 維護。 | …並由蜜雪冰陳維護。 |
| `about_fork_description`（英文） | …is maintained by qiulai22. | …is maintained by MiXueBingChen. |
| 开发者列表条目 | `qiulai22` / github.com/qiulai22 | `蜜雪冰陈` / github.com/CGR0331 |
| 条目角色描述 | HMA-OSS UID 维护者 | HMA-OSS UID 维护者（不变） |

`about_dev_qiulai22` 是资源键名，界面显示的是已换过的人名。
另外全仓库里指向本仓库的地址（更新检查、关于页链接、`updateJson`）统一改成 `CGR0331/MXBC-HMA`。

### 11. 去日志 —— `scripts/strip-logs.sh`

```text
默认档位  Java + 原生层（推荐）
Java 层   R8 -assumenosideeffects 把 Log.v/d/i/w/e 整条删除（release 变体 minify 已开）
原生层    LOGD/LOGI/LOGW/LOGE/LOGV 宏改成空实现，编译期就不产生日志代码，LOGF 保留作 fatal
全清档位  在上面基础上再做源码行级剔除，日志字符串与调用一起摘掉
```

## 版本号规则

构建时由 `scripts/resolve-upstream-version.sh` 读上游**已发布的 Release**（`releases/latest`），把 `versionName`、`versionCode` 覆盖进 `vendor/version.properties`：

- 上游发 `v1.7-xxxxxxxx` → 本仓库构建 `v1.7`，`versionCode` 取该 Release 模块包 `module.prop` 的原值（`1000070`）
- 上游 master 上待发布的开发号（例如 `version.properties` 里的 `1.8`）只作参考，构建取用值为 Release 号

## 触发与发布

```text
每天 UTC 16:00（北京 00:00）比对上游 master 最新 commit
  有更新  -> 拉源码、套补丁、改包名、改署名、去日志、编译、打包、发 Release
  无更新  -> 跳过
手动触发可勾「上游无更新也强制构建」
推送命中 patches/**、scripts/**、upstream.json 或工作流文件时同样自动构建
```

产物是一个模块 zip（内含管理器 APK、backend APK、`arm64-v8a.so`、迁移 helper），
tag 为 `v<上游版本>`，同时进 Actions Artifacts 与 Releases。