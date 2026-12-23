enum ShizukuState { unknown, authorized, notAuthorized, notRunning, notInstalled }

class ShizukuStatusInfo {
  final ShizukuState state;
  final bool installed;
  final bool binderAlive;
  final bool permissionGranted;
  final int? version;
  final int? backendUid;
  final bool shouldShowRationale;

  const ShizukuStatusInfo({
    required this.state,
    required this.installed,
    required this.binderAlive,
    required this.permissionGranted,
    this.version,
    this.backendUid,
    this.shouldShowRationale = false,
  });

  factory ShizukuStatusInfo.unknown() => const ShizukuStatusInfo(
        state: ShizukuState.unknown,
        installed: false,
        binderAlive: false,
        permissionGranted: false,
      );

  factory ShizukuStatusInfo.fromMap(Map<dynamic, dynamic>? raw) {
    final map = raw ?? const <dynamic, dynamic>{};
    final status = map['status'] as String? ?? '';
    final state = switch (status) {
      'authorized' => ShizukuState.authorized,
      'not_authorized' => ShizukuState.notAuthorized,
      'not_running' => ShizukuState.notRunning,
      'not_installed' => ShizukuState.notInstalled,
      _ => ShizukuState.unknown,
    };
    return ShizukuStatusInfo(
      state: state,
      installed: map['installed'] == true,
      binderAlive: map['binderAlive'] == true,
      permissionGranted: map['permissionGranted'] == true,
      version: (map['version'] as num?)?.toInt(),
      backendUid: (map['backendUid'] as num?)?.toInt(),
      shouldShowRationale: map['shouldShowRationale'] == true,
    );
  }

  bool get authorized => state == ShizukuState.authorized;

  bool get needsShellBackendWarning => authorized && backendUid != null && backendUid != 2000;

  String? get detailText => switch (state) {
        ShizukuState.unknown => '状态：正在检测 Shizuku...',
        ShizukuState.notInstalled => '状态：未安装 Shizuku',
        ShizukuState.notRunning => '状态：Shizuku 未运行',
        ShizukuState.notAuthorized => shouldShowRationale
            ? '状态：权限被拒绝，请在 Shizuku 中重新授权'
            : '状态：Shizuku 已运行，尚未授权本应用',
        ShizukuState.authorized => null,
      };
}
