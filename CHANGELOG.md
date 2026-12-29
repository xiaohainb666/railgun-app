# Changelog

## [1.1.0] - 2026-12-29

### Changed
- 内置引擎升级为项目 1 的传参版：`railgun` 按运行内核完整 `uname -r` 选择 `profiles/<release>.txt` 与 `maps/<release>.map`，不再只支持单个写死的 build。
- 随包收录 12.8 / 12.9 / 13.2 三套 84 键 profile 与匹配的 System.map；12.8 为基线，12.9 已真机验证，13.2 为离线适配。
- `MainActivity` 按相对路径部署 `assets/engine/` 下的 `profiles/` 与 `maps/`，自动创建子目录并设置权限；部署时清理 1.0.0/1.0.1 遗留的根目录 `System.map`、`profile-6.12.81.txt`、`profile.txt`。
- `pubspec.yaml` 显式声明 `assets/engine/profiles/` 与 `assets/engine/maps/`，确保子目录被打包。
- 同步项目 1 最新 main 的 `railgun`、`run.sh`、`chain.sh`、`check_uhid.sh`；`ksud` 仍从已安装管理器获取，不随包附带。
- 更新 README、应用内使用手册、引擎适配文档和 `tools/manual-root.sh`。
- 新增 `test/engine_assets_test.dart`，检查三套 profile/map 已随包且脚本按 release 查找对应文件。

## [1.0.1] - 2026-12-25

### Changed
- 越狱后自动打开管理器改为默认开启；判定成功后自动通过 `monkey -p <包名> 1` 打开当前 ROOT 管理器，并写入实时日志。
- 不再随安装包或引擎包附带 `ksud`。运行时从已安装的 ROOT 管理器（如 SukiSU Nova）安装目录的 `lib/arm64/` 中选择体积最大的 `.so`，复制为 `ksud`。
- 移除 `librellrckzlc.so`、`libksud.so` 等固定库名依赖；管理器更新导致库文件改名后无需再改代码。
- 已处于 root 状态时，应用也会先部署运行文件并从当前管理器获取 `ksud`，再执行 `ksud debug info` 校验。
- 更新内置 `chain.sh`、`run.sh`、使用手册和文档中的 ksud 说明。

## [1.0.0] - 2026-12-23

### Added
- 首个正式版：通过 Shizuku 启动 CVE-2026-99235 临时 root 流程，支持 ROOT 管理器选择、五项成功校验、日志、历史记录和拓展功能。
