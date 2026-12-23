# MySUES：Flutter 跨平台工具链升级与 iPhone Duo 适配评估

调研日期：2026-12-23
范围：Flutter、Android 构建工具链、iOS/Xcode、依赖与发布流程。
状态：阶段 1 已实施，并完成本机 Android 构建、真实发布签名验证和 CI 配置增强；版本规则先以 `1.2.3+8004` 验证，下一发布版本已升为 `1.2.4+8005`，现行规则见 [VERSIONING.md](VERSIONING.md)。iOS/Xcode 27.1/iPhone Duo 与设备回归尚待在对应环境执行。

> 2026-12-23 远端热修：`main` 合并后的首次手动 `Flutter_Android` 在 Linux/JDK 17 下进入 release lint 时失败（`url_launcher_android:lintVitalAnalyzeRelease` 调用 Java 21 才有的 `List.removeLast()`，`NoSuchMethodError`）。本机 JDK 21/25 构建正常；已将 workflow 的 Gradle 运行 JDK 固定为 **Zulu 21**，发布仍编译为 Java/Kotlin 17。下面是升级初期的调研记录，其中“CI 保留 JDK17”已被这次实测修正。

## 0. 实施结果（2026-12-23）

已落地的最小兼容升级：

- Gradle Wrapper 从 8.14 升级到 **9.5.0**，并固定官方分发包 SHA-256。
- AGP 从 8.11.1 升级到 **9.3.1**；KGP 从 2.2.20 升级到 **2.4.20**。
- CI 固定的 Flutter 从 3.47.2 统一到本机使用的 **3.50.4**。
- 只保留既有的手动 `Flutter_Android` workflow，并把 `flutter test`、仅以 analyzer error 为失败条件的静态检查、正式签名构建、arm64-only ABI/版本校验及上传全部放在这个入口内。没有额外的 `Flutter_CI`，也不会由 push、PR 或 Release 事件自动启动。
- Kotlin 2.4.20 把旧 `android {}`/`kotlinOptions` 用法提升为脚本编译错误，因此应用脚本已改为显式配置公开的 `ApplicationExtension`，Kotlin 编译目标改为 `kotlin.compilerOptions.jvmTarget = JVM_17`。`newDsl`、`builtInKotlin` 仍为 false，Java/Kotlin 目标仍为 17。
- 升级后的依赖解析暴露了 `home_widget 0.9.0` 的动态 coroutines 请求会选中 `1.12.0-rc01` 预发布版，因此根脚本显式固定稳定版 **coroutines 1.11.0**、**WorkManager 2.12.0**；Glance 1.1.1 的原有固定规则保留。重新解析后 Android release 依赖图无预发布版本。
- `flutter pub get` 在 Flutter 3.50.4 下自动更新了锁文件中的 SDK 约束依赖、分析器排除项、生成的本地化 delegates 与平台插件注册文件；这些是工具生成的配套变更。

已执行的验证：

> 下表包含工具链升级当时针对 `1.2.2+4003` 的 split-per-ABI 验证记录。随后发布版本改为 `1.2.3+8004` 的“arm64-only AAB + APK”方案，旧 split APK 不再是正式交付物；新方案及验证结果见 [VERSIONING.md](VERSIONING.md)。

| 验证 | 结果 |
|---|---|
| Flutter CLI | Flutter 3.50.4 stable / Dart 3.14.4 |
| Gradle Wrapper / AGP / KGP | Gradle 9.5.0 实际运行；应用脚本成功应用 AGP 9.3.1 与 KGP 2.4.20 |
| `flutter test` | **108 个测试全部通过** |
| `flutter analyze` | **0 error、4 warning、85 info**，共 89 条；退出码 1。大部分 info 是 Flutter 3.50 的 Material/Cupertino 弃用提示；没有脚本/编译错误，但这些告警尚未清零 |
| 本机（JDK 21）Android debug | 成功生成 `build/app/outputs/flutter-apk/app-debug.apk` |
| 本机 Gradle 使用 Android Studio JBR 25.0.4.1 | `:app:assembleDebug` **BUILD SUCCESSFUL**；确认 Gradle 9.5.0 可在原报错的 Java 25 上运行 |
| profile split-per-ABI（历史） | 成功生成三个 ABI；`aapt2` 验证 armeabi-v7a=5003、arm64-v8a=6003、x86_64=8003，versionName=1.2.2 |
| 临时测试密钥的 release split-per-ABI（历史） | 三个 ABI 均构建并验签成功（R8/打包已通过），版本码同为 5003/6003/8003；测试签名产物已删除 |
| 给定发布密钥的 1.2.2 release split-per-ABI（历史） | 三个 ABI 构建、验签、zipalign 全部通过；证书 SHA-256 与 `android/app/my-key-alias.jks` 一致，版本码同上；已由统一版本方案取代 |
| 依赖图 | Glance=1.1.1、coroutines=1.11.0、WorkManager=2.12.0、Kotlin stdlib=2.4.20；固定后无预发布坐标 |

验证中发现、尚未在本提交中解决的边界：

- 本机原 `android/key.properties` 是不可提交的本机签名配置，原 `storeFile` 指向另一台机器的 `/Users/hsxmark/...`，会导致 `validateSigningRelease` 失败。已把该忽略文件的本机路径改为相对现有文件的 `storeFile=my-key-alias.jks`，其余密码/alias 字段未改。给定 keystore 的证书 SHA-256 为 `a95b41613e2e17cd412c688ad0b376bb39bf6fe8f450203c6a863741c87c72b8`；后续 arm64 APK 与 AAB 也由同一个密钥签名。
- 历史 1.2.2 split 产物：armeabi-v7a APK 23,806,164 bytes / `7f3a354ac3f6f7191de63bbb3a342f4072028e6a4e7c1ec59c746f1e9238abca`；arm64-v8a APK 25,530,778 bytes / `60a95d3de644d291b213ed2bd0022675a1fbea6b87aba8e953de759a6a3d6428`；x86_64 APK 26,913,985 bytes / `e12ea7778868b48a8358c9fc509ef2cb7a165453708b6a131f8dbf46022d181d`。它们不作为 1.2.3 的发布包。
- `flutter analyze` 不是绿色全清，见上表；本提交没有顺手进行 57 个文件的 Material/Cupertino 迁移。
- 构建与测试仍打印 `liquid_glass_renderer 0.2.0-dev.4` 的 SkSL/Windows shader 警告；该预览依赖不是本次升级引入的版本，但属于应单独处理、真机验证的现存风险。
- Flutter 3.50.4 仍报告 app 与 10 个插件使用传统 KGP、两个 AGP opt-out 属性将来弃用；这些是后续内置 Kotlin/新 DSL 迁移项，不是本次构建失败。
- 真机/模拟器功能冒烟、macOS 上的 Xcode 27.1+ 归档与 iPhone Duo 测试仍待执行。

## 1. 决策摘要

建议把一次零散的 Gradle 修复，改成一条有明确验收门槛的升级路线：

1. **立即方案**：仅在 Android Studio 中把 Gradle JDK 改为已安装的 JDK 21，不升级项目。这能解决“Java 25 不能配合 Gradle 8.14 导入”的 IDE 报错，但不能让项目跟随后续 Flutter。
2. **正式升级目标**：以本机 Flutter 3.50.4 自己的新项目模板为基线，一次对齐 Gradle、AGP、Kotlin Gradle Plugin（KGP）和 CI 的 Flutter 版本。
3. **第一步不要做 AGP 9 的内置 Kotlin/新 DSL 迁移**。先保留项目的两个兼容开关，完成工具链升级和 Android/iOS 构建验证，再单独偿还这项技术债。
4. **升级 Gradle 不会改变 iOS 产物**。要获得 iPhone Duo 的完整显示区域，必须用 Xcode 27.1 或更高版本重新构建 iOS，并验证折叠、旋转、分屏和状态保持。
5. **Flutter 3.50.4 还不是完整的 Duo 折叠感知实现**。它已包含正确的 `UIScreen`/尺寸更新修复，但向 Dart 暴露折叠区、摄像头遮挡区的上游 PR 仍未合并。可以完成基本动态缩放；依赖 `MediaQuery.displayFeatures` 的折叠避让不能假定可用。

正式升级目标：

| 组件 | 目标版本 | 依据 |
|---|---|---|
| Flutter | **3.50.4** | 本机已安装的 stable；包含 Android 3.50.0 回归修复与 iOS Duo 尺寸修复 |
| Dart | **3.14.4** | 随 Flutter 3.50.4 |
| Gradle | **9.5.0** | Flutter 3.50 模板默认值、AGP 9.3 的最低要求、清除 Flutter 警告 |
| Android Gradle Plugin | **9.3.1** | Flutter 3.50 模板默认值 |
| Kotlin Gradle Plugin | **2.4.20** | Flutter 3.50 模板默认值；仅因暂时保留 `builtInKotlin=false` 而继续应用 |
| Gradle 运行 JDK | 本地 **25.0.4.1 / 21** 已验证；远端 workflow 使用 **Zulu 21** | Gradle 9.5 运行支持 Java 17–26；AGP 9.3.1 lint 在 JDK 17 实测失败，见上方热修说明 |
| Java/Kotlin 编译目标 | **17，不变** | 项目现有配置；运行 Gradle 的 JDK 与字节码目标不是一回事 |
| Xcode / iOS SDK | **27.1 或更高** | Apple 的 iPhone Duo 完整显示适配基线 |
| iOS 部署目标 | **15.0，可暂不变** | 项目及当前 Flutter 模板均为 15.0 |

不要把“目标版本”理解成越新越好。当前 Gradle 最新稳定版是 9.9.4，但最新 AGP 9.6 要求 Gradle 9.9.3，已超出 Flutter 3.50.4 自己的模板、验证边界和本文建议的 Kotlin 2.4.20 组合。追最新版会扩大一次升级的变量。

## 2. 项目基线与升级必要性

| 项目 | 当前值 | 证据 |
|---|---|---|
| Gradle | 8.14 | [gradle-wrapper.properties](../android/gradle/wrapper/gradle-wrapper.properties#L5) |
| AGP | 8.11.1 | [settings.gradle.kts](../android/settings.gradle.kts#L22) |
| KGP | 2.2.20 | [settings.gradle.kts](../android/settings.gradle.kts#L23) |
| Java/Kotlin 目标 | 17 | [app/build.gradle.kts](../android/app/build.gradle.kts#L22-L30) |
| AGP 兼容开关 | `android.builtInKotlin=false`、`android.newDsl=false` | [gradle.properties](../android/gradle.properties#L3-L6) |
| Android CI（升级前） | JDK 17、Flutter 3.47.2、手动触发 | [android.yml](../.github/workflows/android.yml#L1-L24) |
| 本机 Flutter | 3.50.4 / Dart 3.14.4 | Flutter 的 `flutter.version.json` |
| Android Studio | 2026.2.3 Patch 1，JBR 25.0.4.1 | `product-info.json` 与 JBR `release` 文件 |

### 2.1 原导入错误的根因与最小修复

[Gradle 8.14.8 兼容矩阵](https://docs.gradle.org/8.14.8/userguide/compatibility.html)明确：Java 25 既不能用于运行 Gradle，也不能作为其工具链；[Gradle 9.1.0 矩阵](https://docs.gradle.org/9.1.0/userguide/compatibility.html)才把 Java 25 的支持起始版本列为 9.1.0。

Android Studio 默认用自带 JBR 运行 Gradle。本机新装的 Android Studio 自带 JBR 仍为 25.0.4.1，且用户配置中没有项目级 Gradle JDK 覆盖，因此切换 IDE 的 Gradle JDK 到已安装的 JDK 21 是当前报错的直接处理方式。`sourceCompatibility = 17` 和 `jvmTarget = 17` 不影响启动 Gradle 的 JVM，不能解决此报错。

### 2.2 为什么现在必须升级工具链

Flutter 3.50 官方[最低 Android 构建工具版本说明](https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions)给出的硬门槛是：

| 依赖 | Flutter 3.47 最低 | Flutter 3.50 最低 | Flutter 3.50 警告线 | Flutter 3.50 模板 |
|---|---:|---:|---:|---:|
| AGP | 8.11.1 | **9.1.1** | 9.3.1 | 9.3.1 |
| Gradle | 8.14.0 | **9.3.1** | 9.5.0 | 9.5.0 |
| KGP（仍应用时） | 2.2.20 | **2.4.10** | 2.4.20 | 2.4.20 |
| JDK | 17 | 17 | 17 | — |

低于最低值或使用 AGP 10+ 时，Flutter 依赖校验会直接失败。官方还特别说明：**`flutter upgrade`/`flutter build` 不会自动把旧项目的 Android 工具版本改好，必须手动迁移 `android/` 配置。**

升级前项目处于 Flutter 3.47.2 的最低组合；本机 3.50.4 则会把当时 Gradle、AGP、KGP 三项全部判为低于错误门限，且 CI 仍固定 3.47.2，存在“CI 和开发者本机是两套 SDK 约束”的实际风险。本次已把两端统一到 3.50.4。

3.50.4 而不是 3.50.0：官方 [Variant API 迁移说明](https://docs.flutter.dev/release/breaking-changes/flutter-gradle-plugin-variant-api)要求至少用 3.50.1，因为 3.50.0 有三项 Android 回归，包括插件构建类型错误、split-per-ABI 版本码遗漏和部分隐藏资源丢失。

## 3. 完整影响面

### 3.1 Gradle、AGP、KGP 是一个联动集合

- **不能单独把 Gradle 改为 9.5 而保留 KGP 2.2.20。** [Kotlin 官方 Gradle 兼容表](https://kotlinlang.org/docs/gradle-configure-project.html)显示 KGP 2.2.20 的完整支持区间到 Gradle 8.14、AGP 8.11.1 为止。Java 25 支持从 Kotlin 2.3 开始，KGP 2.4.20 对 Gradle 9.5、AGP 9.3.1 有对应支持区间。
- **AGP 9 的最低 Gradle 要求**：AGP 9.1 至少 Gradle 9.3.1；AGP 9.3 至少 Gradle 9.5.0。模板把三者固定为 9.3.1/9.5.0/2.4.20 正是为了避免任意组合。
- **Gradle 9 的破坏性变化**：运行时最低 Java 17；Kotlin DSL 使用 Kotlin 2.2；Groovy 4；最低受支持 AGP 8.4、KGP 2.0；Conventions 和多项旧 API 被移除。参见 [Gradle 9 升级说明](https://docs.gradle.org/9.1.0/userguide/upgrading_major_version_9.html)。本项目的旧第三方 Android 模块因此需要真实配置构建来验证。
- **Flutter 3.50 自身改用 AGP Variant API**：标准 `flutter run`、APK、AAR 等输出位置不变，大多数项目无需改脚本。风险集中在自定义 `applicationVariants`、`--split-per-abi` 自定义版本码、读取 Flutter 内部 Gradle 任务、修改输出文件名等。静态检查本项目没有这类自定义回调；[app/build.gradle.kts](../android/app/build.gradle.kts#L32-L40)直接用 `versionCode = flutter.versionCode`。

### 3.2 AGP 9 的默认变化与项目现有兼容开关

AGP 9 默认启用内置 Kotlin 和新 DSL，但 Flutter 3.50 **仍然**向新项目写入 `android.builtInKotlin=false`、`android.newDsl=false`。本项目已由 Flutter migrator 写好这两个开关，应保留到单独迁移阶段。

- 内置 Kotlin 开启后，继续应用 `org.jetbrains.kotlin.android`/`kotlin-android` 会报错；`android.kotlinOptions {}` 也要改成 `kotlin.compilerOptions {}`。
- 新 DSL 开启后，旧 `android {}` 实现和 legacy Variant API 不再可用。项目[根构建脚本](../android/build.gradle.kts#L23-L50)使用 `evaluationDependsOn`、`afterEvaluate`、`gradle.projectsEvaluated`，并按 `KotlinJvmCompile` 类型配置所有子项目；[app 构建脚本](../android/app/build.gradle.kts#L4-L9)仍应用 `kotlin-android` 且使用 `kotlinOptions`。至少要重新验证这些脚本。
- 官方要求 opt-out 的 AGP 9 项目同时设置这两个 false，因为它们互相关联。AGP 10 将移除旧 DSL、旧 Variant API 和这些逃生开关，但当前 Flutter 3.50 明确拒绝 AGP 10。**因此这两个开关是过渡保护，不是永久方案。**

### 3.3 第三方 Flutter 插件的 Android 模块

按当前 `pubspec.lock` 与 pub 缓存，15 个带 Android Gradle 模块的解析包中，10 个仍在 Android 构建脚本中应用传统 KGP：

`device_info_plus`、`file_picker`、`flutter_secure_app`、`home_widget`、`http_certificate_pinning`、`package_info_plus`、`share_plus`、`shared_preferences_android`、`webview_flutter_android`、`workmanager_android`。

结论与边界：

- 保留两个兼容开关时，这些模块可继续走传统 KGP/旧 DSL 路径；不能据此断言升级一定失败或一定通过，必须实际构建。
- 若现在移除 `android.builtInKotlin=false`，这些模块会与 AGP 9 内置 Kotlin 冲突。Flutter 3.50 的发布博客也说明：应用只有在所有插件都支持内置 Kotlin 后，才适合 opt-in AGP 9 新 DSL。
- 各模块的 `compileSdk` 有 34、35、36、Flutter 默认值等差异，部分还用很旧的构建脚本写法；项目根脚本已经把子项目 Java/Kotlin 目标统一到 17，这一“全局覆盖”在升级后也应检查是否仍然生效。
- pub.dev 上已有更新版本：例如 `home_widget` 最新 0.11.0（锁 0.9.0）、`workmanager` 0.10.10（锁 0.9.0+3）、`webview_flutter_android` 4.14.1（锁 4.10.11）、`flutter_local_notifications` 23.2.0（锁 18.0.1）。其中包含可能支持新模式的重构，也有跨多个大版本的 API 变更。**不要把它们和工具链首次升级绑成一个大爆炸式变更**；先保留锁文件，通过工具链基线，再逐包升级、逐包回归。

### 3.4 动态依赖与当前 Glance 固定规则

[根构建脚本](../android/build.gradle.kts#L7-L14)对所有 `androidx.glance` 依赖强制 1.1.1。代码注释说明 `home_widget 0.9.0` 请求 `glance-appwidget:1.+`，可能解析为要求 AGP 9.1、compileSdk 37 的 alpha。`home_widget` 同版本还声明 `work-runtime-ktx:2.+`、`kotlinx-coroutines-android:1.+`。

- 首次升级必须保留 Glance 规则，不能把它当成过去的临时垃圾清理掉。
- 即使 UI 工具链升级到 AGP 9.3，Flutter 默认 compileSdk 仍是 36，不代表可以解除此保护。
- Gradle/AGP/Flutter 升级可能刷新动态版本元数据；需要记录并比较升级前后的 release 依赖图，重点检查 `androidx.glance`、`androidx.work`、Kotlin 标准库/coroutines、AndroidX Core/WebKit。
- 长期最低风险做法是升级 `home_widget` 或对动态依赖改成明确锁定的稳定版本；动态 `+` 本身是独立于本次升级的供应链/可复现性风险。

### 3.5 Flutter 3.50 对共享 Dart 代码和其他平台的影响

项目 `environment` 要求 Dart `>=3.11.0 <4.0.0`，Flutter 3.50.4 使用 Dart 3.14.4，范围兼容。

官方 [Flutter 3.50 破坏性变更索引](https://docs.flutter.dev/release/breaking-changes)中，需要纳入回归的项目：

- **Android 构建与版本码**：见 3.1；本项目的 split-per-ABI 是重点验证项。
- **Android Intent 加固**：release 构建只信任可验证来源提供的 `route`、`dart_entrypoint`、`cached_engine_id` 等 engine extras；普通 deep link 仍支持。本项目小组件通过 `getLaunchIntentForPackage` 打开主界面，没有看到这些 engine extras；通知、小组件、外部链接点击仍要做 release 回归。不要依赖 `flutter run --release --use-application-binary` 动态注入 engine flags。
- **Material/Cupertino 解耦**：Flutter 3.50 正式弃用 `package:flutter/material.dart` 与 `package:flutter/cupertino.dart`，新项目改用 `material_ui`、`cupertino_ui`。项目 `lib`/`test` 中有 **57 个文件**仍引用耦合库。本次升级无需马上全改，预期只是新增 deprecation；但应在后续专门提交中用 `dart fix --apply --code=migrate_design_widgets`，检查第三方组件依赖的 Theme/控件类型与 golden 截图，避免和工具链升级混在一起。
- **文本/输入/渲染行为**：软连字符换行、RTL `WidgetSpan`、部分下拉表单参数等有变化；本项目以中英文 LTR 为主，但仍要跑排版、输入、选择文本、对话框测试。iOS 3.50 还改了触摸调度和 iOS 27 调试/启动路径，属于正向改进，也改变运行时，应做真机对比。
- **其他已启用平台**：共享 Dart 改动可能影响所有平台。移动端作为发布阻断项；若 Windows/Linux/macOS/Web 仍交付，应至少做 release 编译、启动和主要流程冒烟。本次已新增 Linux-hosted Android PR 门禁，但尚无 macOS/iOS 或各桌面平台的自动验证。

### 3.6 iOS 构建、CocoaPods 与 Swift Package Manager

即使不改任何 Swift/Dart 业务代码，升级到 Flutter 3.50.4 也会影响 iOS 构建集成。

- **UIScene 已迁移，正面证据**：[Info.plist](../ios/Runner/Info.plist)已有 `UIApplicationSceneManifest`、`FlutterSceneDelegate`；[AppDelegate.swift](../ios/Runner/AppDelegate.swift#L4-L15)实现 `FlutterImplicitEngineDelegate`。Xcode 27/iOS 27 SDK 强制 UIScene，项目不是尚未迁移的旧模板。仍需用 Xcode 27.1 真编译确认。
- **SwiftPM 默认开启**：[Flutter SPM 文档](https://docs.flutter.dev/packages-and-plugins/swift-package-manager/for-app-developers)说明从 3.44 起默认开启，升级并运行时会自动为现有应用添加 SwiftPM 集成；不支持 SwiftPM 的插件仍回退 CocoaPods。本机 Flutter 3.50.4 的 `features.dart` 也确认 stable 默认开启。
- 当前项目仍是纯 CocoaPods：存在 [Podfile](../ios/Podfile)、[Podfile.lock](../ios/Podfile.lock)，没有 `Package.swift`/`.swiftpm` 应用集成。锁定的 iOS 插件中，**`flutter_local_notifications` 18.0.1 与 `flutter_secure_app` 1.0.7 不含 `Package.swift`**，其余已带 SPM 包声明。所以升级后预计是 **SwiftPM + CocoaPods 回退共存**，不能在第一轮删除 Podfile 或禁用 SwiftPM。
- 新版本 `flutter_local_notifications` 23.2.0、`flutter_secure_app` 1.0.9 已包含 `Package.swift`，可作为未来去掉 CocoaPods 的路线；前者跨多个大版本，须单独立项做 API 迁移和通知回归。
- [Podfile](../ios/Podfile)的自定义 `post_install` 会把所有低于 iOS 15 的 Pod 部署目标提升到 15，是之前为 Xcode 27 硬错误加的修复。保留它；清理 `Pods` 后必须确认仍生效。Flutter 的自动 SPM 迁移可能改动 `project.pbxproj`，应先提交干净基线，再逐行检查 Runner 和 `ScheduleWidget` 扩展的引用、签名、脚本阶段，不能盲目接受。
- CocoaPods Trunk 已进入只读维护期，升级 Flutter 不会自动让所有旧插件支持 SPM。未来先升级两个缺口插件，确认全部依赖均有 SwiftPM 声明，再在独立改动中移除 CocoaPods 并在干净环境归档。

### 3.7 Apple 对 iPhone Duo 的实际要求

依据 [Apple 官方公告](https://developer.apple.com/news/?id=kkphp5qo)、[三步准备指南](https://developer.apple.com/iphone-duo/prepare/)与[详细适配文档](https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo)：

- iPhone Duo 是折叠手机，有紧凑外屏和更大的内屏；支持打开、合上、半折叠、旋转，伴随窗口尺寸、安全区、折叠区和摄像头遮挡变化。
- **不是不用新 SDK 就无法运行**。所有 App 都能在 Duo 运行；用 iOS 26 或更早 SDK 构建只显示在内屏中央并有空白。iOS 27 SDK 会用更多内屏；iOS 27.1 SDK 才优化到充分利用双屏并让系统栏按垂直形式呈现。
- Apple 公告要求/建议用 **Xcode 27.1** 重编译并用 Device Hub 查看所有姿态和方向。**从 2027 年 4 月起，提交的 App/游戏必须包含 iPhone Duo 截图**；带 Duo 截图的商品页会显示优化徽标。因此“发布必须兼容”的合规底线与“真正优化体验”的时间点不同：前者至少要在 2027-04 前准备素材，后者应立即使用 iOS 27.1 SDK 做适配验证。
- 系统级垂直 toolbar/tab bar 是 UIKit/SwiftUI 系统控件能力；Flutter 的 Material/Cupertino 导航是自绘 UI，不会仅因换 SDK 就自动变成 Apple 的原生垂直栏。需要验证后自行用 responsive layout 实现等效可用体验。

### 3.8 Flutter 与 iPhone Duo 的支持现状

截至 2026-12-23：

- Flutter **3.50.4 stable 已包含** `[iPhone Duo] Use the correct UIScreen to report the display size and update when fold/unfold (#195199)` 的 stable 回移 #195690。它修正内/外屏尺寸、折叠后尺寸更新及相关语义。这是升级 3.50.4 的实际收益。
- [Flutter PR #193025](https://github.com/flutter/flutter/pull/193025)（从 Duo 铰链和保留区填充 `MediaQuery.displayFeatures`）仍是 **open、未合并**。stable 3.50.4 不包含该提交；iOS `MediaQuery.displayFeatures` 不能作为完整可用的跨平台折叠信息。 Dart 侧收不到铰链/摄像头区的 posture/fold 数据。
- 结论：**用 Flutter 3.50.4 + Xcode 27.1 可以并应该做基础动态缩放验收，但不能宣称 Flutter 已原生完整适配 Duo 的折叠感知。** 若业务需内容自动避开铰链，可在验证后使用原生 `UIView.reservedRegions`/`UIKit` 桥接插件，或等待上游合并/采用正式版本；不要把未合并 PR 当作可交付依赖。

### 3.9 项目现有源码对 Duo 的适应性与具体热点

已确认的正面条件：

- [Info.plist](../ios/Runner/Info.plist) 在 iPhone 上允许竖屏和两个横屏，没有 `UIRequiresFullScreen` 固定限制；Dart 中没有发现 `SystemChrome.setPreferredOrientations` 强制方向。
- 自定义 iOS Swift 源码未发现 `UIScreen.main`、依赖 `UIDevice.orientation`/`interfaceOrientation` 的布局。小组件 [ScheduleWidget.swift](../ios/ScheduleWidget/ScheduleWidget.swift) 按 `widgetFamily` 决定条目数，不依赖设备屏幕尺寸。
- 项目支持 iPhone/iPad（`TARGETED_DEVICE_FAMILY = "1,2"`），已有部分大屏适配、19 个 Dart 测试文件，App 与 Widget 均有 Privacy Manifest。

仍需重点验证的静态热点：

1. **大屏判定与折叠切换**：[screen_breakpoints.dart](../lib/utils/screen_breakpoints.dart#L3-L8)以 `shortestSide >= 600` 判断大设备；[main_entry_screen.dart](../lib/screens/main_entry_screen.dart#L350-L416)只有“大设备且宽>高”时才用 `NavigationRail`，否则用底部导航。Duo 内屏宽高比/短边变化可能跨过门限，半折叠时尺寸也会变。要验证切换时导航位置、可用性、无溢出；外屏紧凑形态则不能套 iPad 布局。
2. **旋转时可能重建 Tab 状态**：`build` 中用的 `pageStack` 直接在 `Scaffold.body` 与 `Row -> Expanded -> pageStack` 两种树结构间切换。`_cachedPages` 只是缓存 Widget，不是 State；[ScheduleViewContainer](../lib/screens/schedule_view_container.dart#L22)有静态 `GlobalKey`，其他 Tab 没有明显的保活 Key。旋转/展合若切换结构，可能重置滚动位置、输入中状态或页面局部状态。必须验证，必要时用持久 shell/GlobalKey/状态外置/StatefulShellRoute 修复；这应与 Gradle 升级分开做。
3. **折叠/摄像头避让**：项目当前没有 `DisplayFeature`/`MediaQuery.displayFeatures` 逻辑，而 stable 的 iOS 端也尚不能提供该数据。不能期待框架自动避让；要用测试判断哪些页面受影响，再设计间距/安全区/重排。尤其日历网格、长文本对话、弹窗、底部栏与浮动按钮可能跨铰链。
4. **原生表单与系统面板**：`share_plus` 分享面板、`file_picker` 文件选择/照片选择、`flutter_local_notifications` 权限与通知、`webview_flutter_wkwebview` 登录/iOS 27 行为、`home_widget`/`workmanager` 小组件与后台任务，最可能在 regular-width 内屏、分屏和折叠中被系统以 iPad/新形态呈现。它们必须单独测试，而不是只测 Flutter 页面截图。

以上是代码审计发现的**候选风险**，不是已复现缺陷。

## 4. 风险登记表

| 风险 | 级别 | 已知事实 | 缓解与验收 |
|---|---|---|---|
| 只升 Gradle 导致 AGP/KGP 组合不受支持 | 高，确定 | Flutter/Kotlin 兼容表明确；本项目恰在旧支持上限 | 四件套一次对齐；不单独改 wrapper |
| KGP/插件/旧 Gradle API 在配置阶段失败 | 高，需验证 | 15 个 Android 模块中 10 个仍用传统 KGP | 保留两个 opt-out；clean 配置、debug/release 真实构建；逐包升级 |
| 动态依赖或 Glance alpha 漂移 | 高 | 根脚本已有强制规则；home_widget 仍有多个 `+` | 保留规则；记录解析图；锁稳定版本或升级 home_widget |
| split-per-ABI versionCode 或安装签名变化 | 中 | CI 使用 split；Flutter 3.50 改版本码实现 | 检查三 ABI 的 versionCode、ABI 内容、签名、安装覆盖升级 |
| release 产物仅 release 出现问题 | 中 | AGP 同步升级 R8/D8，工作流只在手动 release 构建验证 | 真实签名 release、安装启动、关键原生流程；不只看 debug |
| Flutter 3.50 API/UI 弃用与行为变化 | 中低 | 57 文件仍导入旧 Material/Cupertino；Intent/渲染有变化 | analyze、widget tests、逐平台冒烟；Material 迁移另开提交 |
| iOS SPM 自动迁移破坏工程/签名 | 高 | 3.50 默认启用 SPM，项目当前纯 Pods；Podfile 有自定义钩子 | Mac 干净构建；审阅 `project.pbxproj` diff；保留 Pod 回退与自定义脚本；归档验证 |
| Duo 折叠/旋转丢失页面状态或布局溢出 | 高，需真机/模拟 | breakpoint/树结构切换；非 schedule 页没有明显 GlobalKey | 每个姿态切换测试；必要时重构 shell 保活 |
| Duo 铰链/摄像头语义未对齐 | 高，已确认能力缺口 | Flutter PR #193025 open，stable 不含；iOS displayFeatures 未填充 | 不依赖未合并功能；原生桥接或等正式版；验收以视觉/交互为主 |
| Apple 发布素材/审核不符 | 中高 | 2027-04 起所有提交必须有 Duo 截图 | 增加 27.1 SDK、所有姿态截图、商品页预览、TestFlight/审核检查表 |
| 本机 Flutter 3.50.4 与 CI 3.47.2 不一致 | 原为高，已处理 | 本机曾把旧版本组合判为低于错误门限；本次两侧统一为 3.50.4 | 后续继续用统一版本文件/FVM 约束开发机与 CI |
| 缺少 iOS 与 PR 自动 CI | 流程取舍 | 只有一个手动 `Flutter_Android` workflow，已整合测试、analyze-error 与正式构建；按项目所有者要求不设自动触发 | 需要时手动运行；增 macOS/Xcode 27.1 归档校验与 iPhone Duo 回归；release 签名继续只用 secrets |

## 5. 推荐实施顺序

### 阶段 0：基线和防回滚准备

1. 在独立分支实施，先确认工作区干净。记录当前 Flutter/Android 工具版本和所有锁文件。
2. 用当前栈构建并保存 Android release APK 基线：三个 ABI 的 versionCode、签名证书摘要、文件大小/哈希；记录 release 依赖图。iOS 也应在可用的 Mac/Xcode 27 环境保存一份归档或至少构建日志。
3. 统一 Flutter 3.50.4 版本：更新 CI 的 `flutter-version`；用 FVM/asdf 或团队明确的版本文件让开发机使用同一版本。不要只升级本机而留下 CI 3.47.2。
4. **不要**先改业务 Dart、插件主版本、Gradle wrapper 权限、签名或 release versionCode 规则。

### 阶段 1：最小工具链升级

预期修改仅四处版本相关配置（正式实施时再改，本次文档不代改）：

| 文件 | 目标 |
|---|---|
| [gradle-wrapper.properties](../android/gradle/wrapper/gradle-wrapper.properties) | Gradle 9.5.0 的官方分发包；可添加/更新官方 SHA-256 校验 |
| [settings.gradle.kts](../android/settings.gradle.kts) | AGP 9.3.1、KGP 2.4.20 |
| [android.yml](../.github/workflows/android.yml) | Flutter 3.50.4、测试、per-ABI versionCode 校验；已实施 |
| IDE Gradle JDK | 选择 JDK 21 或 JDK 25；不要把本机绝对路径写进提交的 `gradle.properties` |

同时明确保留：

- `android.builtInKotlin=false`、`android.newDsl=false`；
- Java/Kotlin 目标 17；
- `versionCode = flutter.versionCode` 与 `versionName`；
- Glance 1.1.1 固定规则；
- `scheme`/签名配置、`Podfile` 自定义部署目标修复；
- 所有现有依赖锁版本，首次升级不做无关大版本跃迁。

构建 JDK 的结论：CI 使用 JDK 21（LTS）运行 Gradle，本地已用 JDK 21 与 25 验证；虽然 Gradle/AGP 声明最低 JDK 17，但 JDK 17 下 AGP 9.3.1 的 lint 在本项目依赖上抛出 `NoSuchMethodError`，不作为 CI 基线。不需要把 Java/Kotlin 编译目标改成 25。`android/gradlew`、wrapper JAR 和 `local.properties` 是 Flutter 生成的忽略文件，不提交；生成后确认 wrapper 自身也来自目标 Gradle。

### 阶段 2：Android 验证与 CI 门禁

完成第 6 节 Android 门槛后，才把新工具链称为“已验证”。如出现插件/KGP 失败，优先保持 opt-out 并读取插件最新版说明，分拆插件升级；不要用 `--android-skip-build-dependency-validation` 强行绕过作为交付方案。

### 阶段 3：iOS/SwiftPM/Xcode 27.1 验证

必须在真实 macOS + Xcode 27.1+ 上完成，Windows 上无法替代。让 Flutter 自动添加 SPM 集成，检查 diff，保留 CocoaPods 回退与自定义 Podfile 钩子。先 `--no-codesign` 构建 debug/release，再真实签名 IPA、TestFlight；最后按第 6.3 节做 Duo 全部姿态。不要把“移除 CocoaPods”“升级通知插件”与首次工具链升级混在一起。

### 阶段 4：iPhone Duo 产品级适配

建立独立的 UI 适配任务：验证并修复跨 breakpoint 的状态保持、宽屏布局、弹窗/底部栏/输入法安全区、以及原生选择器。若业务必须知道铰链方向、半折叠角度或摄像头遮挡，设计原生桥接层（基于 iOS 27.1 `UIView.reservedRegions`）或等待 Flutter 正式实现；测试中同时保留普通 iPhone/iPad 的无回归结果。Apple 的“系统垂直栏”不是 Flutter 免费获得的，需要明确要做的导航设计。

### 阶段 5：持续跟进，而非一次升完就结束

1. 每个 Flutter stable 更新先读 breaking changes、最低版本表、Flutter 模板常量，再决定 small patch 是否可原地升。
2. **Android 迁移到内置 Kotlin/新 DSL**：单独分支，先逐包升级支持内置 Kotlin 的插件版本、移除自家 `kotlin-android`/`android.kotlinOptions`、重构根 Gradle 的 Kotlin 类型配置；之后用 `builtInKotlin=true`、再 `newDsl=true` 验证。在 FGP/KGP 插件的警告全部消失前不要删除默认 false。不要提前升到 Flutter 未验证的 AGP 10。
3. **Material/Cupertino 解耦**：独立迁移 57 个 import 与 delegate，处理测试和第三方组件兼容。它现在不是阻断项，但属于 Flutter 未来升级的技术债。
4. **iOS 依赖和 SPM**：逐包升级 `flutter_local_notifications`、`flutter_secure_app` 等，让所有插件支持 SPM，再移除 Podfile/CocoaPods 集成并重新验证 Widget 扩展。macOS host 的长期方向是 Apple Silicon，iOS CI runner 应尽早固定为 Apple Silicon。
5. **依赖可复现性**：清理所有动态 `+` 依赖，升级 `home_widget` 后再评估移除 Glance 强制规则；提交 Gradle dependency verification/locking 或至少 CI 解析图快照。

## 6. 测试清单与通过标准

优先级：**P0 = 阻断升级/发布；P1 = 重要回归；P2 = 次级平台/优化**。下表是正式升级时的工作清单，不代表本次已执行。

### 6.1 工具链与构建产物

| ID | 测试内容 | 通过标准 |
|---|---|---|
| A0 | 升级前基线：当前栈构建 release split APK；保存版本码、ABI、签名摘要、关键日志 | 有可比较基线，基线安全密钥不入库 |
| A1 | 本机及 CI 版本探测：`flutter --version`、`flutter doctor -v`、Gradle `--version`、Gradle 依赖报告 | Flutter 3.50.4 / Dart 3.14.4；Gradle 9.5.0；AGP 9.3.1；KGP 2.4.20；运行 JVM 符合目标；无版本错误 |
| A2 | 删除临时构建输出后的 clean 配置/构建：debug 和 profile | 配置阶段无异常、无未解释的脚本错误；debug/profile 可安装启动 |
| A3 | release：`flutter build apk --release --split-per-abi` | 三个 ABI APK 均成功；产物位置符合 Flutter 标准；签名有效 |
| A4 | 逐 APK 检查 versionCode | 对 base 4003：`armeabi-v7a=5003`、`arm64-v8a=6003`、`x86_64=8003`；不能重复/溢出/退回旧最大值；如实际基线号不同按相同偏移核对 |
| A5 | 检查 APK 中 ABI、版本名、权限、最低/目标 SDK、是否误带 universal | 每个 split 只含预期 ABI；versionName 1.2.2；compile/target 不被无意改变；权限仅预期差异 |
| A6 | release 依赖图 | `androidx.glance` 全部仍为 1.1.1；WorkManager、coroutines、AndroidX、Kotlin 标准库解析版本与基线相比有明确记录；没有意外 alpha/更高 compileSdk 要求 |
| A7 | 真实签名发布流程（Android workflow secrets 或等价环境） | 手动 workflow 产出签名的三个 APK，可上传、覆盖升级；缓存命中/冷缓存都成功 |
| A8 | 发布 JDK 21 完整构建；本地 JDK 25 构建复核 | 两者均通过；JDK 17 在 AGP 9.3.1 lint 实测失败，不用于发布；`compileOptions`/`jvmTarget` 仍为17 |
| A9 | Gradle 告警审阅（`--warning-mode=all` 或等价） | 无来自本项目的致命弃用；第三方 opt-out 造成已知 warning 有记录，不以静默忽略收场 |
| A10 | 生成 wrapper 后核验 | 生成的文件被 gitignore；distribution 与预期一致；不提交 keystore/key.properties/local.properties |

### 6.2 Android 功能与发布回归（P0 为主）

至少覆盖 API 24（Flutter minSdk）、一个中端常用 API（如 33/34）、API 36 设备或模拟器。从旧版商店/发布签名覆盖安装到新版并验证数据迁移，另做一次全新安装。

| 功能域 | P0 必须验证 |
|---|---|
| 启动与数据 | 冷/热启动、首次协议弹窗、应用完整性提示、旧版升级后课表/设置/登录态保留、权限拒绝/恢复 |
| 教务登录/导入 | Dijkstra/Dio 请求、证书固定、Cookie、WebView 登录、从教务抓取与手动导入、超时/失败重试；特别测 release Intent 加固后的正常入口 |
| 课表 | 周视图/日视图、横竖屏、切换周、添加/编辑/删除课程、冲突、颜色选择与保存、跨设备屏幕宽度、滚动位置 |
| 其他页面 | 成绩/培养方案、考试信息新增编辑、个人资料、照片选择/保存、设置、关于/法务；逐页打开弹窗/底部表单并返回 |
| 通知与后台 | 本地通知权限、精确时刻触发、时区、重启后调度、点击通知路由、WorkManager 后台任务在后台/杀进程/省电模式场景 |
| 小组件 | Android `ScheduleWidgetProvider` 内容刷新、空课/过期提示、点击打开、调整尺寸、重启/升级后更新 |
| 原生集成 | WebView、文件选择、照片选择、分享、URL 打开、安全存储、应用包信息/设备信息等原生插件完整闭环 |
| 稳定与性能 | 冷启动无白屏/崩溃、滚动和动画无明显卡顿、后台恢复、无 ANR、崩溃日志为空；合理比较 APK 大小与启动时间但不设不必要的严格数值 |

### 6.3 iPhone Duo 专项：姿态 × 流程矩阵

环境：真实 iPhone Duo（优先）或 Xcode 27.1+ 的 Duo Simulator/Device Hub；macOS 27+；确认安装包用 iOS 27.1 SDK 链接。所有姿态都保持同一登录会话和数据，记录录屏作为证据。

| 姿态/变换 | 必测内容 | 通过标准 |
|---|---|---|
| 合上，外屏竖屏 | 启动、导航、课表、成绩/考试/我的四个 Tab、弹窗、键盘、分享/文件选择 | 无裁切、无交互控件被相机/安全区遮挡；导航可用 |
| 合上，外屏横屏/帐篷立放 | 旋转到横屏；大会/弹窗/WebView 输入；确认外屏实际显示 | 布局与安全区正确；不会因设备旋转误判内容宽度；无黑边或错位 |
| 完全展开，内屏竖长布局 | 宽屏下底部导航/页面内容、课表、表格、卡片、长文本 | 合理利用宽度、不拉伸成难读的长行；无 RenderFlex overflow；可在常规 iPhone 逻辑下操作 |
| 完全展开，内屏横宽布局 | 触发 `shortestSide>=600 && width>height` 的 Rail 路径；逐 Tab 切换；滚动到中部再旋转 | 导航从底部到侧栏/返回后状态可控；无溢出；确认页面 State/滚动位置是否需要保留 |
| 半折叠，书本/竖向铰链 | 打开课表、成绩、详情、确认框、底部 Sheet、键盘；将内容跨折痕 | 关键文字/按钮不被折痕切断或遮住；弹窗和键盘可用；需要时重排/加安全边距 |
| 半折叠，笔记本/桌面横向铰链 | 上半看内容、下半输入/操作；长表单、键盘 | 操作区域在易触达侧；无控件落在无法操作区域；可滚动到全部字段 |
| 打开/合上/旋转过程中 | 在详情页、已输入表单、WebView 登录、弹窗、底部 Sheet、文件选择/分享面板、通知弹出时变换姿态 | 不崩溃、不白屏、不丢已输入内容/不意外返回首页；系统面板方向正确；WebView 不卡死 |
| 内屏分屏/多任务 | 在宽内屏把 App 放左/右、不同宽度/横竖方向；画中画若有 | 窄到接近手机仍可用；不溢出、不依赖固定设备宽度；键盘/弹窗适配 |
| Dynamic Type / 深色 / 中英文 | 如果产品支持，结合不同尺寸与弹窗 | 文本不溢出、可读、可操作，CJK/英文均加载正确 |
| iPhone Duo 小组件 | 主屏 medium/large、锁定/编辑模式、横竖屏、重新展合后刷新 | WidgetKit medium/large 均正常渲染；数据与主 App 同步；点击行为正确 |
| 普通 iPhone/iPad 回归 | 项目支持的普通竖屏 iPhone 与 iPad；iOS 27 真机启动 | Flutter 3.50 没有引入启动崩溃、布局或原生插件回归 |

重点观察：

- `MediaQuery.size`、安全区、键盘 inset 随折叠在**同一会话**中更新；不能只测首次启动。
- 全屏路由/弹窗/底部表单跨越尺寸变化是否保持；保存/取消不会导致重复提交或状态串线。
- 若发现 Tab 滚动、输入或临时状态丢失，应定位到 `_cachedPages`/布局树变化并修复后再发版。
- **Flutter 3.50.4 stable 的 `MediaQuery.displayFeatures` 在 iOS 上没有 Duo 折叠/摄像头数据**。因此验收应区分“基本动态缩放正常”与“能读取铰链姿态并主动避让”；后者需要原生桥接或未来 Flutter 版本。不要用未合并 PR 的模拟能力当作 stable 验收结果。

### 6.4 iOS 构建/签名/发布

| ID | 测试内容 | 通过标准 |
|---|---|---|
| I1 | Apple Silicon Mac，Xcode27.1+；`flutter clean`/`pub get`，首次开启 SPM 自动迁移 | 生成集成成功；完整审阅 `project.pbxproj` 差异，不丢失自定义 `ScheduleWidget` target、脚本或签名配置 |
| I2 | CocoaPods 回退：确认 `flutter_local_notifications` 与 `flutter_secure_app` 被 Pods 管理；清 `Pods`/DerivedData 重建 | Podfile 自定义最低部署目标修复生效；SwiftPM/CocoaPods 共同解析成功；不存在重复符号/链接冲突 |
| I3 | `flutter build ios --no-codesign` 的 debug/release，或模拟器构建 | 两种模式均链接成功；无 Swift 并发/部署目标/Xcode27 lipo 新错误 |
| I4 | 真实签名 `flutter build ipa --release`/Archive + App Store Connect 校验 | Runner 与 `ScheduleWidget` 两个 target 均签名；team、bundle ID、App Group、entitlements、Privacy Manifest 正确 |
| I5 | 检查 IPA/archive：版本 1.2.2、build 4003、ABI/架构、SDK 版本、签名有效性 | 版本号一致，无调试 entitlement；主程序用 iOS27.1+ SDK；不包含调试符号/无用架构问题 |
| I6 | 上传 TestFlight，旧版→新版升级，普通 iPhone/iPad 及 iPhone Duo 真机 | 启动、登录/导入、通知、小组件、后台、文件/分享、WebView 均可用；不崩溃、不白屏；实际显示延伸至完整可用屏幕 |
| I7 | 所有 Duo 姿态与截图 | 按 6.3 通过；准备 App Store Connect 所需 Duo 截图与预览，确认商品页优化徽标/预览；满足 2027-04 起强制截图要求 |

### 6.5 共享代码与其他平台

| ID | 测试 | 优先级 |
|---|---|---|
| G1 | `flutter analyze`、全部 `flutter test`、重点 widget tests 在 Flutter3.50.4/Dart3.14.4 通过；新增/更新的 golden 对比 | P0/P1 |
| G2 | Android/iOS 共用业务回归：教务导入、课程颜色、通知设置、个人资料、本地存储/加密、i18n（中英） | P0 |
| G3 | 若 Web 仍交付：release 构建、缓存更新、WebView/浏览器兼容、viewport safe area；本轮不作 Material 解耦大改 | P1/P2 |
| G4 | 若 Windows/macOS/Linux 仍交付：各平台 release 编译、启动、文件选择、路径/通知等平台插件；macOS 留意 SwiftPM 自动迁移 | P1/P2 |

## 7. 回滚与发布控制

- 工具链变更保持为独立可回滚提交，不同时混入业务改动、依赖大版本升级或 release versionCode 策略修改。回滚是恢复版本四件套并统一回 Flutter 3.47.2；本机若已是 3.50.4，需要另装/切换到 3.47.2 才能复现旧构建。
- 首次失败优先判断是工具链组合、插件、SPM 迁移还是业务代码，不要用禁用版本校验、删 Podfile、删兼容开关或全局忽略警告来“假通过”。
- 不要发布未经真实签名 release 与 TestFlight/真机验证的产物。Google Play/App Store 的 versionCode/版本上传不可撤回式降级；产物校验不通过就停在内部渠道。
- 本次升级不改变本地用户数据格式；若后续为了适配 Duo 修改持久化/路由则需要另设迁移与回滚方案。

## 8. 最终建议

- **必须做**：把 Android 工具链从 8.14/8.11.1/2.2.20 升级到 Gradle 9.5.0 / AGP 9.3.1 / KGP 2.4.20，同时把 CI 和开发机统一到 Flutter 3.50.4；保留 Java/Kotlin 目标17、两个 AGP 兼容开关和 Glance 版本约束。
- **必须测**：Android 三 ABI 的 release split APK、真实签名、覆盖升级、小组件/通知/WorkManager/WebView 等原生闭环；iOS 在 Apple Silicon Mac+Xcode27.1 的真实签名 IPA、SwiftPM+CocoaPods 混合构建、TestFlight 以及 Duo 全姿态/状态保持。
- **不要误判**：Gradle 升级不能替代 iOS/Xcode 更新，也不能自动解决 Flutter 自绘 UI 的大屏/折叠布局，更不能弥补 Flutter stable 尚缺的 Duo 铰链数据。
- **分阶段**：先建立绿色工具链基线，再做 iOS UI/Duo 产品适配与 Material/Cupertino、内置 Kotlin/新 DSL、SwiftPM-only、插件大版本等独立迁移。这样每次只有一个主要风险维度，后续每个 Flutter stable 都有明确的升级和回归入口。

## 9. 主要依据

- Gradle：[8.14.8 Java 兼容矩阵](https://docs.gradle.org/8.14.8/userguide/compatibility.html)、[9.1.0 兼容矩阵](https://docs.gradle.org/9.1.0/userguide/compatibility.html)、[Gradle 9 升级说明](https://docs.gradle.org/9.1.0/userguide/upgrading_major_version_9.html)
- Kotlin：[Gradle 插件兼容表](https://kotlinlang.org/docs/gradle-configure-project.html)、[Kotlin 2.3.0 的 Java 25 支持](https://blog.jetbrains.com/kotlin/2025/12/kotlin-2-3-0-released)
- Flutter：[Android 构建工具最低版本](https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions)、[Flutter Gradle Plugin 使用 Variant API](https://docs.flutter.dev/release/breaking-changes/flutter-gradle-plugin-variant-api)、[3.50 新特性](https://flutter.dev/blog/whats-new-in-flutter-3-50)、[SPM for app developers](https://docs.flutter.dev/packages-and-plugins/swift-package-manager/for-app-developers)、[UIScene adoption](https://docs.flutter.dev/release/breaking-changes/uiscenedelegate)、[breaking changes index](https://docs.flutter.dev/release/breaking-changes)
- Flutter 源代码（本机 3.50.4）：`packages/flutter_tools/lib/src/android/gradle_utils.dart`、`features.dart`、`packages/flutter_tools/gradle/src/main/kotlin/DependencyVersionChecker.kt`，以及 git tag `3.50.4` 的历史
- Flutter iPhone Duo：[PR #193025](https://github.com/flutter/flutter/pull/193025)（截至 2026-12-23 open）；stable 3.50.4 已含 #195690 的 UIScreen 回移
- Apple：[Prepare and submit your apps for iPhone Duo](https://developer.apple.com/news/?id=kkphp5qo)、[三步准备指南](https://developer.apple.com/iphone-duo/prepare/)、[Preparing your app for iPhone Duo](https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo)、[Tech Talk 111461](https://developer.apple.com/videos/play/tech-talks/111461/)
- 项目：本文引用的 Android/iOS 构建文件、`pubspec.lock`、本机 pub 缓存中的锁定插件源码与 CI workflow
