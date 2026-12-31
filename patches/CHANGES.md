# 相对上游的改动清单

上游仓库：`qiulai22/hma-oss-uid`（分支 `master`）
本仓库只保存补丁与构建流程，上游源码在构建时现场拉取。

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

### 5. native 层日志（构建期处理，不进补丁）
- `scripts/strip-logs.sh` 把 `LOGD/LOGI/LOGW/LOGE/LOGV` 宏替换为空实现，`LOGF` 保留（fatal 中止用）

### 6. R8 编译期去日志（构建期处理，不进补丁）
- 向 `*/proguard-rules.pro` 注入 `-assumenosideeffects` 规则，release 编译期抹掉残留的 `android.util.Log` / `PrintStream` 调用
## 0002-self-update-endpoints.patch

### 7. 更新地址全部指向本仓库
- `publication/module-template/module.prop`：`updateJson` 由 `qiulai22/hma-oss-uid/master/update.json` 改为 `raw.githubusercontent.com/CGR0331/MXBC/main/update.json`
- `app/.../data/AppConstants.kt`：`UPDATE_CHECK_URL` 由上游 releases API 改为 `api.github.com/repos/CGR0331/MXBC/releases/latest`
- `app/.../ui/fragment/AboutFragment.kt`：关于页 GitHub 入口改为 `github.com/CGR0331/MXBC`

### 8. 模块更新数据
- 仓库根 `update.json` 由构建流程自动生成并提交，`zipUrl` 指向本仓库 Release 里的模块 zip，`changelog` 指向对应 Release 页面

## 0004-module-identity.patch

### 9. 模块身份
- `publication/module-template/module.prop`：`name` 由 `HMA-OSS UID` 改为 **隐藏应用**
- `publication/module-template/module.prop`：`author` 固定为 **MiXueBingChen**

## 版本号规则

构建时由 `scripts/resolve-upstream-version.sh` 读上游**已发布的 Release**（`releases/latest`），把 `versionName`、`versionCode` 覆盖进 `vendor/version.properties`：

- 上游发 `v1.7-xxxxxxxx` → 本仓库构建 `v1.7`，`versionCode` 取该 Release 模块包 `module.prop` 的原值（`1000070`）
- 上游 master 上待发布的开发号（例如 `version.properties` 里的 `1.8`）只作参考，构建取用值为 Release 号
