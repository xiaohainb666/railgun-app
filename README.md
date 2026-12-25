# Railgun

Railgun 是一个面向 **vivo PD2505 / iQOO 15、Android 17、内核 `6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k`** 的 Material 3 极简 Flutter 应用，通过 Shizuku 启动内置的 CVE-2026-99235 临时 root 利用链，并对越狱结果做严格验证。

- 包名：`com.railgun`
- 应用名：`Railgun`
- 版本：`1.0.1+2`
- 图标：由用户提供的图片生成（48–192 px mipmap）
- 平台：Android 7.0+，仅打包 `arm64-v8a`（目标设备）
- 正式版签名：独立 release 密钥，证书 SHA-256 `d9bd…426b`（完整值见下文「签名」）

## 功能

### 首页
- **Shizuku 状态卡**：真实检测未安装 / 未运行 / 未授权 / 已授权；绿色对勾或红色叉号；点击卡片重新检测，未授权时点击请求权限；下拉刷新。
- **一键越狱**：Shizuku 已授权（UID 2000）后才允许启动；未授权只提示，不执行。
- **ROOT 管理器**：自动识别 SukiSU Nova / SukiSU Ultra / KernelSU / KernelSU Next / FinaSU，可手动选择并保存。
- **拓展功能**、**使用手册**二级页面。
- **设备信息**：运行时读取内核版本、型号、系统指纹、SELinux 状态；漏洞利用方式固定显示 `CVE-2026-99235`；加载中显示 `检测中...`，失败显示 `未获取到`。

### 一键越狱
1. 检查 Shizuku 授权与后端 UID；必要时将内置 `railgun`、`ksud_bind`、`ksud_from_manager.sh`、`System.map`、`chain.sh`、`run.sh` 等资产部署到 `/data/local/tmp/ek99235`。
   - `ksud` 不再随安装包附带，而是从已安装的管理器目录 `lib/arm64/` 中选择最大的 `.so` 文件复制为 `ksud`，不依赖固定库文件名。
2. 若 `kernelsu` 尚未加载，则通过 `run.sh` 启动 CVE-2026-99235 链并轮询 `run.log` / `chain.log` / `DONE`。
3. 依次验证五项：
   - `/proc/modules` 含 `kernelsu`
   - `/system/bin/su -c id` 同时包含 `uid=0(root)` 与 `context=u:r:ksu:s0`
   - `getenforce` 为 `Enforcing`
   - `ksud debug info` 含 `lkm: true` 与 `runtime_mode: late-load`
   - `DONE` 为 `ok`
4. 成功时写入日志 `[SUCCESS] 越狱成功`、保存历史，并按拓展功能开关执行清理 / 自动打开管理器；失败时不执行这两个动作，并记录原因。

已处于 root 状态时不再跑漏洞链，只做验证；若临时目录被清理，会使用本应用上次成功验证的 DONE 缓存（日志中明确标注）。

### 拓展功能
- 越狱后清理临时目录：默认开启，执行 `rm -rf /data/local/tmp/ek99235`。
- 越狱后自动打开管理器：默认开启，通过 `monkey -p <包名> 1` 启动当前管理器。
- 两个开关使用原生 SharedPreferences 持久化。

### 日志与历史
- **日志**：等宽终端风格，自动滚动到底部，可清空，初始显示 `暂无日志`。
- **历史**：显示管理器名、`CVE-2026-99235`、时间、设备型号（蓝色胶囊）、内核版本（浅蓝胶囊）、状态与耗时；点击查看五项判定和完整日志。本地最多保存最近 30 条。

### 使用手册
应用内《使用手册》覆盖 Shizuku 授权、CVE-2026-99235 流程、五项成功判定、拓展功能、实时/历史日志字段、设备信息自动检测与异常处理。另附引擎适配文档：

- [`docs/ADAPTING.md`](docs/ADAPTING.md)
- [`docs/engine-README.md`](docs/engine-README.md)

## 架构

```
lib/
  main.dart                    MaterialApp + 强制浅色主题
  theme/                       #F2F6FB 背景、电击青蓝 / 栗棕 / 常盘台米白、Material 3
  pages/
    app_shell.dart             IndexedStack + 悬浮胶囊导航（仅 3 个 Tab）
    home_page.dart             状态卡、一键越狱、功能菜单、设备信息
    log_page.dart              实时终端日志
    history_page.dart          历史列表
    history_detail_page.dart   判定明细 + 本次完整日志
    extended_features_page.dart 两个持久化开关
    manual_page.dart           完整中文使用手册
  state/app_state.dart         状态、越狱编排、校验、后处理、历史
  services/                    MethodChannel 封装
  models/                      Shizuku / DeviceInfo / Log / History
android/app/src/main/kotlin/com/railgun/MainActivity.kt
  com.railgun.MainActivity      Shizuku 状态/授权、设备信息、Shell 桥、管理器、
                                原生 SharedPreferences 和资产部署
```

### 原生通道
| Channel | 方法 |
|---|---|
| `stellar/shizuku` | `checkShizukuStatus`、`requestShizukuPermission`，以及 `statusChanged` 回调 |
| `stellar/device_info` | `getKernelVersion`、`getDeviceModel`、`getSystemFingerprint`、`getSelinuxStatus` |
| `stellar/shell` | `runCommand`、`prepareEngine` |
| `stellar/managers` | `getInstalledManagers` |
| `stellar/prefs` | `getString` / `setString` / `getBool` / `setBool` |

Shell 命令通过反射调用 Shizuku API 13.1.5 的私有静态方法 `Shizuku.newProcess(String[], String[], String)` 执行；`ShizukuProvider` 已按标准声明在 Manifest 中，authority 为 `${applicationId}.shizuku`。

## 构建

远程 x86_64 构建机环境：
- Flutter 3.50.3（Dart 3.14.3）
- JDK 21
- Android SDK `android-36`、`build-tools/36.0.0`、NDK `28.2.13676358`
- Shizuku API/Provider `13.1.5`

```bash
export ANDROID_HOME=/path/to/android-sdk
export ANDROID_SDK_ROOT=$ANDROID_HOME
export JAVA_HOME=/path/to/jdk-21
export PATH=/path/to/flutter/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH
cd railgun
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

- 发布 APK：`build/app/outputs/flutter-apk/app-release.apk`（arm64-v8a，约 19.7 MB；1.0.1 已移除随包的 `ksud`）。
- release 签名读取 `android/key.properties`（其中 `storeFile=key/railgun-release.jks`，相对于 `android/`）。签名材料不随仓库分发；没有这些文件时 release 构建不会签名，debug 构建不受影响。
- ABI 在 `android/app/build.gradle.kts` 固定为 `arm64-v8a`；在 8 GB 内存的构建机上 Gradle 堆设为 `-Xmx3G`（`android/gradle.properties`）。
- R8 与资源压缩保持关闭（`isMinifyEnabled=false`、`isShrinkResources=false`），保证 `MainActivity` 通过反射调用 Shizuku 私有方法 `newProcess` 的行为与已验证的 debug 版一致；`proguard-rules.pro` 已保留相应 keep 规则。

调试构建（与验证过的 debug 版一致）：

```bash
flutter build apk --debug --target-platform android-arm64
```

## 验证状态

- `flutter analyze`：无问题（CI 中 ran in 6.4s）。
- `flutter test`：10 项测试全部通过，覆盖模型、格式化、历史 JSON 序列化，以及使用模拟 MethodChannel 的一键越狱编排（全新链成功、已 root 使用缓存、失败时不后处理、自动打开管理器默认开启）。
- `flutter build apk --release --target-platform android-arm64`：成功，`app-release.apk` 约 19.7 MB；arm64-v8a；含 AOT 库 `lib/arm64-v8a/libapp.so`、`lib/arm64-v8a/libflutter.so` 与 8 个 engine 资产（不含 `ksud`）；`ShizukuProvider`、authority `com.railgun.shizuku` 与 `INTERACT_ACROSS_USERS_FULL` 均保留；无 `kernel_blob.bin`。
- 1.0.1 的 GitHub Actions 验证：[Build APK #51691475605](https://github.com/xiaohainb666/railgun-app/actions/runs/51691475605)。
- 签名验证：`apksigner verify` 通过（APK Signature Scheme v2；v1 未启用）；签名证书 `CN=Railgun, OU=Personal, O=Railgun, L=Local, ST=Local, C=CN`，证书 SHA-256 `d9bdfe1305726d9f58cf81eb7eca52dfc70f39a309c1f79aa449fccd6137426b`，与 debug 版签名不同。
- 真机：用户已在手机上验证 debug 版功能正常；release 版尚未在真机上安装验证。

## 安装

本仓库只包含源码，不包含预编译 APK 和签名材料。请自行构建并用你的 release keystore 签名。

**从 debug 版升级到 release 版**：两者签名不同，直接覆盖安装会报“签名不一致”。请先卸载 debug 版，再安装 release 版。卸载 debug 版会清掉应用内的历史记录与拓展开关（不影响聊天和引擎数据）；如需保留，请先截图或导出日志。安装时需允许“未知来源”。

## 签名

- 签名材料（keystore、`key.properties`）不随仓库分发，也不应提交到 Git。
- 原正式版证书 SHA-256：`d9bdfe1305726d9f58cf81eb7eca52dfc70f39a309c1f79aa449fccd6137426b`（公钥指纹）。
- 重新构建时使用自己的 keystore，并按 `android/app/build.gradle.kts` 的读取路径放到 `android/key/` 与 `android/key.properties`；这两个路径已被 `.gitignore` 忽略。

## 已知限制
- 本机为 arm64 手机环境，release 所需的 x86_64 AOT 工具在 QEMU 下会崩溃，因此 release 改在远程 x86_64 沙箱构建；手机上的 debug 版通过 QEMU 包装的 x86_64 AOT 工具链构建。
- release 版为控制反射风险关闭了 R8/资源压缩，体积约 25 MB；debug 版约 90 MB。
- 应用不改写 boot/system/vbmeta；CVE-2026-99235 得到的是临时 root，重启后失效。
- 内置引擎的符号/偏移只适配 `6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k`；内核更新后需重新适配。
- 支持的 ROOT 管理器包名清单固定；如需其他管理器需在 `MainActivity.kt` 的 `MANAGER_PACKAGES` 中添加。
- 设备上 Shizuku 需以 shell（UID 2000）身份运行；root 后端会被一键越狱拒绝。

## 不走 App：手动脚本

前提：必须拿到 **uid 2000（shell）** 的终端。可以用 PC 的 `adb shell`、无线调试，或支持 Shizuku 的终端（如 `rish`）。用 root shell 或普通 App 运行会被引擎/脚本拒绝；如果 `/proc/modules` 已有 `kernelsu`，说明已经 root，不需要再跑漏洞链。

引擎文件已经在手机：

- `/sdcard/Download/DSH-Go/ek99235-pd2505/`
- `/sdcard/Download/DSH-Go/railgun-app/manual-root.sh`（同一份脚本也放在引擎目录）

进入 uid 2000 的 shell 后：

```sh
# 准备资产 + 只读预检（输出 SLIDE=0x... 才继续）
sh /sdcard/Download/DSH-Go/railgun-app/manual-root.sh prepare

# 正式运行链并自动打印五项检查结果
sh /sdcard/Download/DSH-Go/railgun-app/manual-root.sh run
```

脚本只做：复制到 `/data/local/tmp/ek99235`、`chmod`、`check_uhid.sh`、`run.sh`、等待 `DONE`、检查 `RECLAIM=ok`/`PARKING`、五项验证。**它不会 kill PARKING 的 railgun，也不会自动执行 `rm -rf` 清理**；清理命令只在最后提示。如果预检没有 `SLIDE=0x`，或者日志出现 `PARKING`，先重启到干净状态再试，不要手动杀进程。

不用脚本的等价核心命令：

```sh
id -u    # 必须是 2000
D=/data/local/tmp/ek99235
SRC=/sdcard/Download/DSH-Go/ek99235-pd2505
mkdir -p "$D"
cp "$SRC"/railgun "$SRC"/ksud_bind "$SRC"/ksud_from_manager.sh "$SRC"/System.map "$SRC"/chain.sh "$SRC"/run.sh "$SRC"/check_uhid.sh "$SRC"/profile-6.12.81.txt "$D"/
chmod 755 "$D"/railgun "$D"/ksud_bind "$D"/ksud_from_manager.sh "$D"/*.sh
sh "$D"/check_uhid.sh
# 确认输出 SLIDE=0x... 后再执行：
sh "$D"/run.sh
```

之后查看 `run.log`、`chain.log`、`DONE`，并验证：

```sh
grep '^kernelsu ' /proc/modules
/system/bin/su -c id          # 应包含 uid=0(root) 与 context=u:r:ksu:s0
getenforce                    # 应为 Enforcing，而不是 Permissive
/data/local/tmp/ek99235/ksud debug info
cat /data/local/tmp/ek99235/DONE   # 应为 ok
```

脚本本身未在本轮设备上执行验证（本轮 Shizuku 未运行）；已通过 `sh -n` 语法检查，且其中的每个步骤与上面的引擎 README / 真机记录一致。
