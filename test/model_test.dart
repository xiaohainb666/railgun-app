import 'package:flutter_test/flutter_test.dart';
import 'package:railgun/models/device_info.dart';
import 'package:railgun/models/history_entry.dart';
import 'package:railgun/models/log_entry.dart';
import 'package:railgun/models/shizuku_status.dart';
import 'package:railgun/util/formatters.dart';

void main() {
  test('ShizukuStatusInfo maps native authorized payload', () {
    final info = ShizukuStatusInfo.fromMap({
      'status': 'authorized',
      'installed': true,
      'binderAlive': true,
      'permissionGranted': true,
      'version': 13,
      'backendUid': 2000,
      'shouldShowRationale': false,
    });
    expect(info.state, ShizukuState.authorized);
    expect(info.authorized, isTrue);
    expect(info.needsShellBackendWarning, isFalse);
    expect(info.detailText, isNull);
  });

  test('ShizukuStatusInfo distinguishes not running and not installed', () {
    final notRunning = ShizukuStatusInfo.fromMap({
      'status': 'not_running',
      'installed': true,
      'binderAlive': false,
      'permissionGranted': false,
    });
    expect(notRunning.state, ShizukuState.notRunning);
    expect(notRunning.detailText, contains('未运行'));

    final notInstalled = ShizukuStatusInfo.fromMap({
      'status': 'not_installed',
      'installed': false,
      'binderAlive': false,
      'permissionGranted': false,
    });
    expect(notInstalled.state, ShizukuState.notInstalled);
    expect(notInstalled.detailText, contains('未安装'));
  });

  test('Shizuku root backend is flagged', () {
    final info = ShizukuStatusInfo.fromMap({
      'status': 'authorized',
      'backendUid': 0,
    });
    expect(info.needsShellBackendWarning, isTrue);
  });

  test('DeviceInfo shows loading and failure fallbacks', () {
    const loading = DeviceInfo(loading: true);
    expect(loading.show(null), '检测中...');
    const loaded = DeviceInfo(loading: false);
    expect(loaded.show(null), '未获取到');
    expect(loaded.show('V2505A'), 'V2505A');
  });

  test('HistoryEntry survives JSON round trip', () {
    final now = DateTime(2026, 12, 19, 10, 0, 0);
    final entry = HistoryEntry(
      id: '1',
      managerName: 'SukiSU Nova',
      managerPackage: 'com.sukisu.nova',
      cve: kCveId,
      timestamp: now,
      deviceModel: 'V2505A',
      kernelVersion: '6.12.81-test',
      success: false,
      durationMs: 106400,
      checks: const {'kernelsu': true, 'su': false, 'done': true},
      logs: [
        LogEntry(
          time: now,
          level: LogLevel.error,
          message: '[ERROR] 测试失败',
        ),
      ],
      cleanupAfterSuccess: true,
      openManagerAfterSuccess: false,
    );
    final restored = HistoryEntry.fromJson(entry.toJson());
    expect(restored.managerName, 'SukiSU Nova');
    expect(restored.success, isFalse);
    expect(restored.durationLabel, '106.4s');
    expect(restored.checks['su'], isFalse);
    expect(restored.logs.single.level, LogLevel.error);
    expect(restored.logs.single.message, '[ERROR] 测试失败');
    expect(restored.timestamp, now);
  });

  test('Compact text truncates with ellipsis', () {
    expect(compactText('abc', max: 10), 'abc');
    expect(compactText('abcdefghijkl', max: 4), 'abcd…');
  });
}
