# 上游仓库地图（自动生成）

- 文件总数: 539
- 总体积: 4428.5 KiB

## 语言构成

- `.xml`: 168
- `.kt`: 141
- `.java`: 37
- `.sh`: 29
- `.png`: 23
- `.md`: 19
- `.webp`: 19
- `(no ext)`: 16
- `.cpp`: 13
- `.hpp`: 12
- `.py`: 11
- `.yml`: 10

## 顶层结构

```
.gitattributes
.github/
  FUNDING.yml
  ISSUE_TEMPLATE
  workflows
.gitignore
.gitmodules
.upstream-sha
CREDITS.md
HideMyAss-OSS.svg
LICENSE.md
README.md
README_EN.md
app/
  build.gradle.kts
  proguard-rules.pro
  src
build.gradle.kts
build_uid_native.py
common/
  build.gradle.kts
  proguard-rules.pro
  src
crowdin.yml
external/
  AndroidVMTools
fastlane/
  metadata
gradle/
  libs.versions.toml
  wrapper
gradle.properties
gradlew
gradlew.bat
local.properties.example
package_uid_payload.py
publication/
  UID7.3-SOURCE.md
  UPSTREAM.json
  changelog.d
  changelogs
  generate_release_notes.py
  manager-migration
  module-template
  package_module.py
  strip_manager_profiles.py
settings.gradle.kts
stub/
  .gitignore
  build.gradle.kts
  proguard-rules.pro
  src
uid-native/
  LOADER-LICENSE
  UID-LICENSE
  exports.map
  install-backend.sh
  runtime
  tests
update.json
```

## 构建/包管理文件

- `build.gradle.kts`
- `app/build.gradle.kts`
- `common/build.gradle.kts`
- `external/AndroidVMTools/build.gradle.kts`
- `external/AndroidVMTools/settings.gradle`
- `stub/build.gradle.kts`
- `uid-native/runtime/CMakeLists.txt`
- `zygote/build.gradle.kts`

## 入口候选

- 未识别到常见入口文件名

## 配置文件

- `.github/FUNDING.yml`
- `.github/ISSUE_TEMPLATE/bug_report.yml`
- `.github/ISSUE_TEMPLATE/config.yml`
- `.github/workflows/build-uid-module.yml`
- `.github/workflows/crowdin.yml`
- `.github/workflows/issue.yml`
- `.github/workflows/main.yml`
- `.github/workflows/pull_request.yml`
- `crowdin.yml`
- `external/AndroidVMTools/.github/workflows/publish.yml`
- `external/AndroidVMTools/gradle.properties`
- `external/AndroidVMTools/gradle/libs.versions.toml`
- `external/AndroidVMTools/gradle/wrapper/gradle-wrapper.properties`
- `gradle.properties`
- `gradle/libs.versions.toml`
- `gradle/wrapper/gradle-wrapper.properties`
- `version.properties`

## 版本号文件

- 未发现独立 VERSION 文件

## 候选改点（TODO/FIXME，最多 20 条）

- `zygote/src/main/java/org/frknkrc44/hma_oss/zygote/service/HMAService.kt:428` // TODO: Add more when needed
- `uid-native/runtime/ext/zygisk.hpp:82` Since your module class's code runs with either Zygote's privilege in pre[XXX]Specialize,
- `uid-native/runtime/ext/zygisk.hpp:83` or runs in the sandbox of the target process in post[XXX]Specialize, the code in your class
- `uid-native/runtime/ext/zygisk.hpp:192` // When this option is set, your module's library will be dlclose-ed after post[XXX]Specialize.
- `uid-native/runtime/ext/zygisk.hpp:207` // All API methods will stop working after post[XXX]Specialize as Zygisk will be unloaded
- `uid-native/runtime/ext/zygisk.hpp:213` // This API only works in the pre[XXX]Specialize methods due to SELinux restrictions.
- `uid-native/runtime/ext/zygisk.hpp:215` // The pre[XXX]Specialize methods run with the same privilege of zygote.
- `uid-native/runtime/ext/zygisk.hpp:230` // This API only works in the pre[XXX]Specialize methods.
- `uid-native/runtime/ext/zygisk.hpp:231` // Accessing the directory returned is only possible in the pre[XXX]Specialize methods
- `.github/ISSUE_TEMPLATE/bug_report.yml:54` description:  Please check [Actions](https://github.com/frknkrc44/HMA-OSS/actions/workflows/main.yml) for the latest CI 
- `common/src/main/java/icu/nullptr/hidemyapplist/common/app_presets/CustomROMPreset.kt:88` // TODO: Add more custom ROM apps
- `common/src/main/java/icu/nullptr/hidemyapplist/common/app_presets/SuspiciousAppsPreset.kt:46` // TODO: Add more suspicious apps by checking for libs
- `common/src/main/java/icu/nullptr/hidemyapplist/common/app_presets/SuspiciousAppsPreset.kt:56` // TODO: Add more suspicious apps by checking for files
- `common/src/main/java/icu/nullptr/hidemyapplist/common/app_presets/SuspiciousAppsPreset.kt:120` // TODO: Add more suspicious apps
- `app/src/main/res/xml/settings_logging.xml:24` <!-- TODO: Add detailed interception log toggle (add another screen for details) -->
- `app/src/main/java/icu/nullptr/hidemyapplist/util/WikiUtils.kt:26` // TODO: Add more languages
- `app/src/main/java/org/frknkrc44/hma_oss/ui/fragment/StatsFragment.kt:90` // TODO: Add other options when required
- `external/AndroidVMTools/build.gradle.kts:53` // TODO: description.set("")
- `external/AndroidVMTools/src/main/java/com/v7878/vmtools/Hooks.java:140` //TODO: riscv64
- `external/AndroidVMTools/src/main/java/com/v7878/vmtools/Hooks.java:149` //TODO: check signatures

## 高频改动位置建议

- 改默认配置/端口/常量：优先看 `## 配置文件` 与入口文件的常量区
- 改功能逻辑：从 `## 入口候选` 进，按调用链找实现文件
- 改版本号：看 `## 版本号文件` 与 package.json / pyproject.toml / Cargo.toml 的 version 字段
- 改构建方式：看 `## 构建/包管理文件` 与 `upstream.json` 的 build_command
- 加新文件：直接放进 vendor/ 对应目录，make-patch 会把它写进补丁
