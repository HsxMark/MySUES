# MySUES 版本号规范

更新时间：2026-12-23
状态：规则从 `1.2.3+8004` 起执行；当前源码版本为 **`1.2.4+8005`**，待按 workflow 生成 1.2.4 的新产物。

## 规则

项目只维护一个权威版本来源：[pubspec.yaml](../pubspec.yaml)：

```yaml
version: 1.2.4+8005
```

- `+` 前面的 `MAJOR.MINOR.PATCH`（当前是 `1.2.4`）是**展示版本号**。只使用数字和句点；Apple `CFBundleShortVersionString` 和华为展示版本都使用它。
- `+` 后面的正整数 `N`（当前是 `8005`）是**全局构建号**。Apple `CFBundleVersion`、Android 基础 `versionCode` 和华为读取的 `versionCode` 都使用它。
- `N` 必须在所有渠道统一、单调递增。每次向任何公开商店或测试渠道交付新构建前，先决定唯一的 `N+1`，所有平台共用；不接受各渠道分别维护计数器。
- `N` 是正整数。`8005` 恰好是四位数字，但“四位”不是平台规则，不要截断、取模或复用低四位；到达 `10000` 后继续正常递增。
- 发布版本名不要加 `-beta`、`-Build.2` 等后缀。预发布构建用新的全局构建号区分。
- 版本号不能回退。上限按 Google Play 的 `versionCode <= 2100000000` 控制。

### 为什么只改 `1.2.2` 的最后一个数字不够

`1.2.2` 是 `versionName`/`CFBundleShortVersionString`，对用户可见，但不用于 Android/华为判断新旧。系统用整数 `versionCode` 决定是否允许覆盖升级。Flutter 的 `+` 后半段才是这个整数。

此前 `1.2.2+4003` 中的 “4003” 是构建号，不是版本名 `C` 位。只把 `1.2.2` 改成 `1.2.3` 而保留相同构建号，Android 和华为会认定为同一构建，用户不会收到正常升级。

## 当前映射

当前 `1.2.4` 发布使用 `1.2.4+8005`；此前的 `1.2.3+8004` 和 `1.2.2+4003` 仅作为历史构建记录保留：

| 渠道/产物 | 展示版本 | 构建号 / versionCode |
|---|---|---:|
| Google Play，上传 arm64 AAB（`build/app/outputs/bundle/release/app-release.aab`） | `1.2.4` | `8005` |
| 华为 AppGallery、应用宝、官网或其他 Android 商店，上传单个 arm64 APK（`MySUESv1.2.4-arm64-v8a-release.apk`） | `1.2.4` | `8005` |
| Apple App Store / TestFlight，Runner | `1.2.4` | `8005` |
| Apple 小组件扩展 `ScheduleWidget` | `1.2.4` | `8005` |
| 应用内“关于”页 | `1.2.4 (8005)` | `8005` |

Android 基础配置由 Flutter 从 `pubspec.yaml` 注入：

- `versionName = flutter.versionName` → `1.2.4`
- `versionCode = flutter.versionCode` → `8005`

Apple 的两个 target 也从 Flutter 的 `Generated.xcconfig` 读取：

- `CFBundleShortVersionString = $(FLUTTER_BUILD_NAME)` → `1.2.4`
- `CFBundleVersion = $(FLUTTER_BUILD_NUMBER)` → `8005`

### Android ABI 范围

本项目 Android 正式发布只支持 **arm64-v8a**。这是有意的兼容性取舍：32 位 `armeabi-v7a` 和 `x86_64` 设备/模拟器不能安装正式 Android 包。若以后要恢复这些设备，需要重新评估包体积与多 APK 版本码，不能把当前 arm64 产物当成兼容多架构。

只在命令行带 `--target-platform android-arm64` 不够：它限制 Flutter 引擎/Dart AOT，但 DataStore 等第三方库仍可能带其他 ABI 的小型 `.so`，使清单被误标成支持多种 ABI。因此 [app/build.gradle.kts](../android/app/build.gradle.kts) 的 `defaultConfig.ndk.abiFilters` 明确清空并只加入 `arm64-v8a`，把第三方原生库也过滤掉。正式构建同时传 `--target-platform android-arm64` 并依赖该 Gradle 过滤。

### APK 发布文件名

Android 正式 APK 沿用项目既有 GitHub Release 的命名风格：

```text
MySUESv{展示版本}-arm64-v8a-release.apk
```

当前 `1.2.4` 对应 `MySUESv1.2.4-arm64-v8a-release.apk`；后续 `1.2.5` 对应 `MySUESv1.2.5-arm64-v8a-release.apk`，`1.3.0` 对应 `MySUESv1.3.0-arm64-v8a-release.apk`。保留 `v`、小数点与 `-release`，与之前的 Release 资产一致。Flutter 原始输出仍是 `app-release.apk`；正式 workflow 在校验完它之后重命名为上述文件名，再上传 Actions artifact 和 GitHub Release。手工在本地构建时也要改名后交付，不能把未改名的文件当作正式命名。

## 发布产物规则

### Google Play：AAB

```bash
flutter build appbundle --release --target-platform android-arm64
```

上传 `build/app/outputs/bundle/release/app-release.aab`。基础模块版本是当前源码的 `1.2.4 (8005)`，只含 `arm64-v8a` 原生库。Google Play 会从 App Bundle 生成并管理面向设备的 split；这些 Play 内部生成的分包编号不需要、也不应该拿来与 Apple 的构建号对齐。

### 华为 AppGallery / 应用宝 / 官网 / 其他 Android 渠道：单个 arm64 APK

```bash
flutter build apk --release --target-platform android-arm64
```

上传 `build/app/outputs/flutter-apk/MySUESv1.2.4-arm64-v8a-release.apk`。这是只包含 `arm64-v8a` 的单个 APK，`versionCode=8005`；体积约 24.35 MiB（以实际构建为准），相比多 ABI APK 约 65.2 MiB 明显减小。华为、应用宝和 GitHub Release 上传的是同一个文件（字节完全相同，只是命名一步完成）。

即使只编译一个 ABI，也不要加 `--split-per-abi`。Flutter 只在显式 split 模式下给 ABI 加版本码；单目标的普通 APK 保持基础 `versionCode=N`。

### 不再把 split-per-ABI 产物作为正式发布包

Flutter 对 `flutter build apk --release --split-per-abi` 自动应用：

| ABI | 规则 | `1.2.2+4003` 的实际版本码 | 当前 `1.2.4+8005` 的预期 |
|---|---|---:|---:|
| armeabi-v7a | `base + 1000` | 5003 | 不再产出/上传 |
| arm64-v8a | `base + 2000` | 6003 | 不再产出/上传 |
| x86_64 | `base + 4000` | 8003 | 不再产出/上传 |
| arm64 APK / AAB 基础模块 | `base` | — | **8005** |

这是 Flutter 为 Google Play 多 APK 的“每个 APK 必须有不同 versionCode”规则所加的偏移。不要使用 `-P force-version-code-ignoring-abi=true` 后继续向 Play 上传这些 split APK；Flutter 官方文档明确建议只有非 Play 场景才考虑该绕过参数。

## 历史迁移：1.2.2+4003 → 1.2.3+8004

`1.2.2+4003` 的实际发布产物已经出现过三个不同的 Android 构建号和一个 Apple 构建号。对已经安装到用户设备的版本，其内部版本码无法追溯修改。

因此 `1.2.3` 使用 **8004**：

- 高于本地产出的最大 Android 版本码 **8003**；
- 高于原 Android arm64 版本码 **6003** 和 armeabi-v7a **5003**；
- 高于原 Apple 构建号 **4003**。

上线前仍需在 Play Console、App Store Connect/TestFlight、AppGallery Connect 和各测试渠道核对是否存在更大的历史版本码。若存在，应把待发布版本整体提高到一个高于所有历史值的新 `N`，再同时构建各平台。

如果某商店拒收并要求重传，不要把该渠道单独升到 `N+1`。应停止其余渠道发布，统一以 `N+1` 重新构建和上传所有候选产物。

## CI 门禁

[.github/workflows/android.yml](../.github/workflows/android.yml) 在正式签名构建中：

1. 从 `pubspec.yaml` 解析唯一的版本来源，要求格式为数字 `A.B.C` 加正整数 `N`，且 `N <= 2100000000`；
2. 以 `--target-platform android-arm64` 构建 arm64 APK 与 Google Play AAB；
3. 用 Android SDK 的 `aapt2` 读取 APK 的 `versionName`、`versionCode`，必须分别等于 `pubspec` 的当前值（现在应为 `1.2.4`、`8005`），且 `native-code` 只能是 `arm64-v8a`；
4. 下载固定版本、固定 SHA-256 的 bundletool，读取 AAB 清单，要求 `versionName`、`versionCode` 同样为 `1.2.4`、`8005`；并检查 AAB 的 `base/lib` 只包含 `arm64-v8a`；
5. 将校验通过的 APK 重命名为 `MySUESv{version_name}-arm64-v8a-release.apk`；
6. 上传 `release-arm64-apk` artifact（压缩包中保留上述名称）与 `release-google-play-aab`，不发布 split APK。

仓库只保留 **一个** workflow：既有的 `.github/workflows/android.yml`（Actions 中显示为 `Flutter_Android`）。测试、analyzer 错误检查、正式签名构建、ABI/版本校验和上传都在这个手动入口内完成；没有额外的 `Flutter_CI` 或其他自动 workflow，不会因为 `git commit`、push、PR 更新或发布 GitHub Release 自动启动。

### GitHub Release 手动附件

### 手动运行与附加到 GitHub Release

1. 在 GitHub Actions 中选择 `Flutter_Android` → **Run workflow**，并选择要构建的分支或 tag。选择 `v1.2.4` tag 时会自动检查 tag 与 `pubspec` 的 `1.2.4` 一致。
2. 若该 tag 已存在对应的 GitHub Release，workflow 会执行 `gh release upload --clobber`，把 `MySUESv{展示版本}-arm64-v8a-release.apk` 附到该 Release。如果 Release 尚未创建，则先创建 Release，再手动运行 workflow；也可以先从 Actions artifact 下载同名 APK 后手工上传。
3. 在普通分支手动运行不会上传到任何 GitHub Release，只生成 Actions artifacts。若要手动发布正式 APK 到 GitHub Release，请使用匹配 tag 的 ref。

附着 Release 的 token 需要 `contents: write`，workflow 已显式声明该权限。这个步骤只处理 APK；Google Play 的 AAB 仍从 `Flutter_Android` 手动运行的 `release-google-play-aab` artifact 获取，不作为 GitHub Release 附件。

## 历史实施验证（`1.2.3+8004`）

- `flutter pub get` 成功；`flutter test`：108 个测试全部通过。
- Android 生成配置：`flutter.versionName=1.2.3`、`flutter.versionCode=8004`。
- arm64 APK：25,530,778 字节（约 24.35 MiB），SHA-256 `9ab4fe4465912134fe2454b0ba1683468423d398d75fc02f3277ef3baa93f554`；`aapt2` 读取 `versionCode=8004`、`versionName=1.2.3`，`native-code='arm64-v8a'`；APK 内 `lib/` 仅有 `arm64-v8a/libapp.so`、`libflutter.so`、`libdatastore_shared_counter.so`。
- Google Play AAB：25,594,313 字节（约 24.4 MiB），SHA-256 `92b3fbca20e70e3dbcd2a701d567a637478d23f6dd227e5e2a5a874e9cb90823`；`bundletool 1.18.3 dump manifest` 读取 `versionCode=8004`、`versionName=1.2.3`；`base/lib/` 下只有 `arm64-v8a`。Flutter 的符号检查确认 AAB 含调试符号元数据。
- arm64 APK 通过 `apksigner` v2 验签和 `zipalign`；AAB 通过 Flutter 符号检查和签名验证。两者证书 SHA-256 均为 `a95b41613e2e17cd412c688ad0b376bb39bf6fe8f450203c6a863741c87c72b8`，与给定 keystore 一致。
- 本机是 Windows，不能生成/校验 iOS archive。仓库内 Runner 与 `ScheduleWidget` 的目标配置均使用 `FLUTTER_BUILD_NUMBER` 和 `FLUTTER_BUILD_NAME`；在 macOS 接线时必须先 `flutter clean && flutter pub get`（或正常 iOS 构建自动重建）让 `Generated.xcconfig` 重新生成，再检查 archive 中实际值是当前 `1.2.4 (8005)`。本机遗留的忽略文件 `ios/Flutter/Generated.xcconfig` 仍是旧环境生成的值，不进入 Git，也不是发布依据。

当前 `1.2.4+8005` 只完成版本源升级，尚未在本机重新构建 APK/AAB；请通过 `Flutter_Android` workflow 或本地重新构建获取 1.2.4 产物，不要上传仍为 1.2.3 (8004) 的旧本地文件。

## 后续修改版本的操作

1. 同时更新 [pubspec.yaml](../pubspec.yaml) 的展示版本与全局构建号，例如从 `1.2.4+8005` 改为 `1.2.5+8006`。
2. 更新 [CHANGELOG.md](../CHANGELOG.md) 与 [中文变更记录](CHANGELOG.zh-Hans.md)。
3. 构建 arm64 AAB、arm64 APK 和 iOS archive，确认三处实际版本字段都是新值。若需上传 GitHub Release：先创建 tag 和 Release，再手动运行 `Flutter_Android` 并选择该 tag；APK 附件名类似 `MySUESv1.2.5-arm64-v8a-release.apk`。
4. 各商店全部通过后再逐渠道发布；若某个平台需重传，全部平台统一使用下一个构建号重做。

## 不采用的做法

- 不把 `versionName` 改成 `versionCode` 整数来强行同名；它们是两个不同用途的字段。
- 只用 `versionName` 的 C 位更新来期待 Android/华为升级；上游判断核心是 `versionCode`。
- 不继续用“手工把 `+` 后的数字写成看起来像某 ABI 的值”的办法；让唯一构建号 `N` 成为所有正式包的基准。
- 不把 Play 从 AAB 生成的内部分包编号当成产品版本号，也不为跨平台对齐而关闭 Play 的正常分包机制。

## 依据

- [Flutter：构建并发布 Android 应用](https://docs.flutter.dev/deployment/android#update-the-apps-version-number)
- [Android：对应用进行版本控制](https://developer.android.com/studio/publish/versioning)
- [Google Play：多 APK 支持与版本码规则](https://developer.android.com/google/play/publishing/multiple-apks#VersionCodes)
- [Apple：准备分发 App](https://developer.apple.com/documentation/xcode/preparing-your-app-for-distribution)
- [Apple：CFBundleVersion](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleversion)
- [Apple：CFBundleShortVersionString](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleshortversionstring)
- [Huawei：AppGallery 版本号说明](https://developer.huawei.com/consumer/cn/doc/App/agc-help-apptest-release-testapp-0000002292711385)
- [Huawei：版本升级与 versionCode](https://developer.huawei.com/consumer/cn/doc/doccenter-distribution/game-center-upgrade-version-0000002660208653)
