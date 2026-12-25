# Changelog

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
