import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/device_info.dart';
import '../models/history_entry.dart';
import '../models/log_entry.dart';
import '../models/shizuku_status.dart';
import '../services/device_info_service.dart';
import '../services/manager_service.dart';
import '../services/prefs_service.dart';
import '../services/shell_service.dart';
import '../services/shizuku_service.dart';
import '../util/formatters.dart';

class AppState extends ChangeNotifier {
  static const String engineDir = '/data/local/tmp/ek99235';
  static const String engineKmi = 'android16-6.12';
  static const String _historyPrefsKey = 'history_v1';
  static const String _managerPrefsKey = 'manager_package';
  static const String _cleanupPrefsKey = 'cleanup_after_success';
  static const String _openManagerPrefsKey = 'open_manager_after_success';
  static const String _lastDonePrefsKey = 'last_done_ok';

  final ShizukuService _shizukuService = ShizukuService();
  final DeviceInfoService _deviceInfoService = DeviceInfoService();
  final ShellService _shell = ShellService();
  final ManagerService _managerService = ManagerService();
  final PrefsService _prefs = PrefsService();

  ShizukuStatusInfo shizuku = ShizukuStatusInfo.unknown();
  bool shizukuChecking = false;
  DeviceInfo device = DeviceInfo.loadingState();
  final List<LogEntry> logs = [];
  final List<HistoryEntry> history = [];
  List<ManagerInfo> managers = [];
  ManagerInfo? selectedManager;
  bool cleanupAfterSuccess = true;
  bool openManagerAfterSuccess = false;
  bool jailbreaking = false;
  bool initialized = false;

  bool _lastDoneOk = false;
  bool _initStarted = false;
  String _savedManagerPackage = '';
  List<LogEntry> _currentRunLogs = [];
  bool _currentRunParkingSeen = false;

  AppState() {
    _shizukuService.onStatusChanged = (info) {
      shizuku = info;
      notifyListeners();
    };
  }

  Future<void> initialize() async {
    if (_initStarted) return;
    _initStarted = true;
    await _loadPrefs();
    await refreshManagers();
    await Future.wait<void>([
      refreshShizuku(),
      refreshDevice(),
    ]);
    initialized = true;
    notifyListeners();
  }

  Future<void> _loadPrefs() async {
    cleanupAfterSuccess = await _prefs.getBool(_cleanupPrefsKey, fallback: true);
    openManagerAfterSuccess = await _prefs.getBool(_openManagerPrefsKey, fallback: false);
    _savedManagerPackage = await _prefs.getString(_managerPrefsKey);
    _lastDoneOk = await _prefs.getBool(_lastDonePrefsKey, fallback: false);
    final rawHistory = await _prefs.getString(_historyPrefsKey);
    history.clear();
    if (rawHistory.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawHistory);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              history.add(HistoryEntry.fromJson(Map<String, dynamic>.from(item)));
            }
          }
        }
      } catch (_) {
        // Corrupt history is not fatal; start with an empty list.
      }
    }
  }

  Future<void> _saveHistory() async {
    try {
      await _prefs.setString(
        _historyPrefsKey,
        jsonEncode(history.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
    }
  }

  Future<void> refreshHome() async {
    await Future.wait<void>([
      refreshShizuku(),
      refreshDevice(),
      refreshManagers(),
    ]);
  }

  Future<void> refreshShizuku() async {
    shizukuChecking = true;
    notifyListeners();
    try {
      shizuku = await _shizukuService.checkStatus();
    } finally {
      shizukuChecking = false;
      notifyListeners();
    }
  }

  Future<void> refreshDevice() async {
    device = DeviceInfo.loadingState();
    notifyListeners();
    device = await _deviceInfoService.getAll();
    notifyListeners();
  }

  Future<void> refreshManagers() async {
    final list = await _managerService.getInstalledManagers();
    managers = list;
    ManagerInfo? chosen;
    if (selectedManager != null) {
      for (final manager in list) {
        if (manager.package == selectedManager!.package) {
          chosen = manager;
          break;
        }
      }
    }
    if (chosen == null && _savedManagerPackage.isNotEmpty) {
      for (final manager in list) {
        if (manager.package == _savedManagerPackage) {
          chosen = manager;
          break;
        }
      }
    }
    if (chosen == null && list.isNotEmpty) {
      chosen = list.first;
    }
    selectedManager = chosen;
    if (chosen != null && chosen.package != _savedManagerPackage) {
      _savedManagerPackage = chosen.package;
      await _prefs.setString(_managerPrefsKey, chosen.package);
    }
    notifyListeners();
  }

  Future<void> selectManager(ManagerInfo manager) async {
    selectedManager = manager;
    _savedManagerPackage = manager.package;
    await _prefs.setString(_managerPrefsKey, manager.package);
    notifyListeners();
  }

  Future<bool> requestShizukuPermission() async {
    shizukuChecking = true;
    notifyListeners();
    try {
      final granted = await _shizukuService.requestPermission();
      shizuku = await _shizukuService.checkStatus();
      return granted || shizuku.authorized;
    } finally {
      shizukuChecking = false;
      notifyListeners();
    }
  }

  Future<void> setCleanupAfterSuccess(bool value) async {
    cleanupAfterSuccess = value;
    notifyListeners();
    await _prefs.setBool(_cleanupPrefsKey, value);
  }

  Future<void> setOpenManagerAfterSuccess(bool value) async {
    openManagerAfterSuccess = value;
    notifyListeners();
    await _prefs.setBool(_openManagerPrefsKey, value);
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  void _addLog(String message, {LogLevel level = LogLevel.info}) {
    final entry = LogEntry(time: DateTime.now(), level: level, message: message);
    logs.add(entry);
    if (jailbreaking) {
      _currentRunLogs.add(entry);
    }
    notifyListeners();
  }

  bool _isAlreadyRootedModules(String modules) {
    return RegExp(r'^kernelsu\s', multiLine: true).hasMatch(modules);
  }

  Future<bool> _waitForChain() async {
    final deadline = DateTime.now().add(const Duration(seconds: 180));
    final runCursor = _LogCursor('ENGINE');
    final chainCursor = _LogCursor('CHAIN');
    String done = '';

    while (DateTime.now().isBefore(deadline)) {
      final snapshot = await _readEngineSnapshot();
      if (snapshot == null) {
        _addLog('[ERROR] 无法读取引擎状态文件', level: LogLevel.error);
        return false;
      }
      if (snapshot.done.isNotEmpty) done = snapshot.done;
      _consumeLog(runCursor, snapshot.runLog);
      _consumeLog(chainCursor, snapshot.chainLog);
      if (done.isNotEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    if (done.isEmpty) {
      _addLog('[WARN] 等待 DONE 标记超时（180s）', level: LogLevel.warn);
      return false;
    }

    if (done == 'ok') {
      // The engine may still be verifying KSU and restoring its fake cred.
      // Give it a short grace period so RECLAIM=ok / PARKING reaches the log.
      final graceEnd = DateTime.now().add(const Duration(seconds: 12));
      while (DateTime.now().isBefore(graceEnd)) {
        final snapshot = await _readEngineSnapshot();
        if (snapshot == null) break;
        _consumeLog(runCursor, snapshot.runLog);
        _consumeLog(chainCursor, snapshot.chainLog);
        if (snapshot.runLog.contains('RECLAIM=ok') ||
            snapshot.runLog.contains('PARKING')) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }

    _flushCursor(runCursor);
    _flushCursor(chainCursor);

    if (runCursor.lastText.contains('PARKING')) {
      _currentRunParkingSeen = true;
    }
    if (runCursor.lastText.contains('RECLAIM=ok')) {
      _addLog('[OK] 引擎已完成自动回收，KSU 接管 root', level: LogLevel.success);
    } else if (_currentRunParkingSeen) {
      _addLog('[WARN] 引擎仍处于 PARKING，请勿 kill，重启可清理', level: LogLevel.warn);
    }
    return done == 'ok';
  }

  Future<EngineSnapshot?> _readEngineSnapshot() async {
    final result = await _shell.run(
      'cat $engineDir/DONE 2>/dev/null; echo; '
      'echo __RUN__; cat $engineDir/run.log 2>/dev/null; echo; '
      'echo __CHAIN__; cat $engineDir/chain.log 2>/dev/null',
      timeout: const Duration(seconds: 15),
    );
    if (result.timedOut) return null;
    if (result.error != null && result.stdout.isEmpty) return null;
    final text = result.stdout;
    final runIndex = text.indexOf('__RUN__');
    final chainIndex = text.indexOf('__CHAIN__');
    if (runIndex < 0 || chainIndex < 0 || chainIndex < runIndex) return null;
    final done = text.substring(0, runIndex).trim();
    final runLog = text
        .substring(runIndex + '__RUN__'.length, chainIndex)
        .trim();
    final chainLog = text.substring(chainIndex + '__CHAIN__'.length).trim();
    return EngineSnapshot(done: done, runLog: runLog, chainLog: chainLog);
  }

  void _consumeLog(_LogCursor cursor, String fullText) {
    if (fullText == cursor.lastText) return;
    String delta;
    if (fullText.startsWith(cursor.lastText)) {
      delta = fullText.substring(cursor.lastText.length);
    } else {
      // The script truncates its log at the beginning of a run.  If a partial
      // read raced with that truncation, restart this cursor cleanly.
      cursor.pending = '';
      delta = fullText;
    }
    cursor.lastText = fullText;
    final combined = cursor.pending + delta;
    final parts = combined.split('\n');
    cursor.pending = parts.removeLast();
    for (final line in parts) {
      final trimmed = line.trimRight();
      if (trimmed.isEmpty) continue;
      _addLog('[${cursor.source}] $trimmed', level: LogLevel.engine);
    }
  }

  void _flushCursor(_LogCursor cursor) {
    final line = cursor.pending.trimRight();
    if (line.isNotEmpty) {
      _addLog('[${cursor.source}] $line', level: LogLevel.engine);
    }
    cursor.pending = '';
  }

  Future<Map<String, bool>> _runVerification({required bool allowCachedDone}) async {
    final checks = <String, bool>{};

    _addLog('[INFO] Checking /proc/modules for kernelsu...');
    final modulesResult = await _shell.run('cat /proc/modules',
        timeout: const Duration(seconds: 10));
    final modulesOk = _isAlreadyRootedModules(modulesResult.stdout);
    checks['kernelsu'] = modulesOk;
    _addLog(
      modulesOk
          ? '[OK] /proc/modules 中找到 kernelsu'
          : '[ERROR] /proc/modules 中未找到 kernelsu${modulesResult.error == null ? '' : '（${modulesResult.error}）'}',
      level: modulesOk ? LogLevel.success : LogLevel.error,
    );

    _addLog('[INFO] Running /system/bin/su -c id...');
    final suResult = await _shell.run('/system/bin/su -c id 2>&1',
        timeout: const Duration(seconds: 20));
    final suOutput = suResult.stdout;
    final suOk = suOutput.contains('uid=0(root)') &&
        suOutput.contains('context=u:r:ksu:s0');
    checks['su'] = suOk;
    if (suOutput.trim().isNotEmpty) {
      _addLog('[INFO] su output: ${compactText(suOutput, max: 600)}',
          level: LogLevel.info);
    }
    if (!suResult.success && suResult.error != null) {
      _addLog('[ERROR] su 执行失败：${suResult.error}', level: LogLevel.error);
    }
    _addLog(
      suOk
          ? '[OK] su 输出包含 uid=0(root) 与 context=u:r:ksu:s0'
          : '[ERROR] su 输出不满足 uid=0(root) / context=u:r:ksu:s0',
      level: suOk ? LogLevel.success : LogLevel.error,
    );

    _addLog('[INFO] Running getenforce...');
    final enforceResult = await _shell.run('getenforce',
        timeout: const Duration(seconds: 10));
    final enforceOutput = enforceResult.stdout.trim();
    final enforceOk = enforceOutput == 'Enforcing';
    checks['getenforce'] = enforceOk;
    _addLog(
      enforceOk
          ? '[OK] getenforce = Enforcing'
          : '[ERROR] getenforce = ${enforceOutput.isEmpty ? '(空)' : enforceOutput}',
      level: enforceOk ? LogLevel.success : LogLevel.error,
    );

    _addLog('[INFO] Running ksud debug info...');
    final ksudResult = await _shell.run(
      'if [ -x $engineDir/ksud ]; then $engineDir/ksud debug info 2>&1; '
      'else ksud debug info 2>&1; fi',
      timeout: const Duration(seconds: 20),
    );
    final ksudOutput = ksudResult.stdout;
    final ksudOk = ksudOutput.contains('lkm: true') &&
        ksudOutput.contains('runtime_mode: late-load');
    checks['ksud'] = ksudOk;
    if (ksudOutput.trim().isNotEmpty) {
      _addLog('[INFO] ksud debug info: ${compactText(ksudOutput, max: 600)}',
          level: LogLevel.info);
    }
    _addLog(
      ksudOk
          ? '[OK] ksud debug info 包含 lkm: true 与 runtime_mode: late-load'
          : '[ERROR] ksud debug info 缺少 lkm: true 或 runtime_mode: late-load',
      level: ksudOk ? LogLevel.success : LogLevel.error,
    );

    _addLog('[INFO] Checking DONE=ok...');
    final doneResult = await _shell.run('cat $engineDir/DONE 2>/dev/null',
        timeout: const Duration(seconds: 10));
    final fileDone = doneResult.stdout.trim();
    var doneOk = fileDone == 'ok';
    var usedCache = false;
    if (!doneOk && fileDone.isEmpty && allowCachedDone && _lastDoneOk) {
      doneOk = true;
      usedCache = true;
    }
    checks['done'] = doneOk;
    _addLog(
      doneOk
          ? (usedCache
              ? '[OK] DONE=ok（使用上次成功验证缓存）'
              : '[OK] DONE=ok')
          : '[ERROR] DONE=${fileDone.isEmpty ? '(缺失)' : fileDone}',
      level: doneOk ? LogLevel.success : LogLevel.error,
    );

    return checks;
  }

  Future<void> _runPostActions(ManagerInfo? manager) async {
    if (cleanupAfterSuccess) {
      _addLog('[INFO] Execute: rm -rf $engineDir');
      final result = await _shell.run('rm -rf $engineDir',
          timeout: const Duration(seconds: 15));
      _addLog(
        result.success
            ? '[OK] 临时目录已清理：$engineDir'
            : '[ERROR] 清理失败：${result.error ?? result.stderr.trim()}',
        level: result.success ? LogLevel.success : LogLevel.error,
      );
    }

    if (openManagerAfterSuccess) {
      if (manager == null) {
        _addLog('[WARN] 未检测到 ROOT 管理器，跳过自动打开', level: LogLevel.warn);
      } else {
        _addLog('[INFO] 打开管理器：${manager.name} (${manager.package})');
        final result = await _shell.run(
          "monkey -p '${manager.package}' 1",
          timeout: const Duration(seconds: 15),
        );
        _addLog(
          result.success
              ? '[OK] 已请求打开管理器'
              : '[ERROR] 打开管理器失败：${result.error ?? result.stderr.trim()}',
          level: result.success ? LogLevel.success : LogLevel.error,
        );
      }
    }
  }

  Future<void> _recordHistory({
    required DateTime startedAt,
    required ManagerInfo? manager,
    required bool success,
    required Map<String, bool> checks,
  }) async {
    final entry = HistoryEntry(
      id: startedAt.microsecondsSinceEpoch.toString(),
      managerName: manager?.name ?? '未检测到管理器',
      managerPackage: manager?.package ?? '',
      cve: kCveId,
      timestamp: startedAt,
      deviceModel: device.deviceModel?.trim().isNotEmpty == true
          ? device.deviceModel!.trim()
          : '未获取到',
      kernelVersion: device.kernelVersion?.trim().isNotEmpty == true
          ? device.kernelVersion!.trim()
          : '未获取到',
      success: success,
      durationMs: DateTime.now().difference(startedAt).inMilliseconds,
      checks: Map<String, bool>.from(checks),
      logs: List<LogEntry>.unmodifiable(_currentRunLogs),
      cleanupAfterSuccess: cleanupAfterSuccess,
      openManagerAfterSuccess: openManagerAfterSuccess,
    );
    history.insert(0, entry);
    if (history.length > 30) {
      history.removeRange(30, history.length);
    }
    await _saveHistory();
    notifyListeners();
  }

  Future<void> startJailbreak() async {
    if (jailbreaking) return;
    if (!shizuku.authorized) return;
    if (shizuku.needsShellBackendWarning) return;

    final manager = selectedManager;
    final startedAt = DateTime.now();
    _currentRunLogs = [];
    _currentRunParkingSeen = false;
    var checks = <String, bool>{};
    var success = false;
    jailbreaking = true;
    notifyListeners();

    try {
      _addLog('[INFO] 开始一键越狱流程');
      _addLog('[INFO] 当前管理器：${manager?.name ?? '未检测到管理器'}');

      final pre = await _shell.run('cat /proc/modules',
          timeout: const Duration(seconds: 10));
      if (!pre.success) {
        _addLog('[ERROR] 读取 /proc/modules 失败：${pre.error ?? pre.stderr.trim()}',
            level: LogLevel.error);
      }
      final alreadyRooted = _isAlreadyRootedModules(pre.stdout);

      if (alreadyRooted) {
        _addLog('[INFO] 检测到 kernelsu 已加载，跳过 CVE-2026-99235 利用链，仅执行验证',
            level: LogLevel.info);
        _addLog('[INFO] 部署运行文件到 $engineDir...');
        final prepared = await _shell.prepareEngine();
        if (prepared['success'] != true) {
          _addLog('[ERROR] 部署操作失败：${prepared['error'] ?? '未知错误'}',
              level: LogLevel.error);
        } else {
          final managerPackage = manager?.package ?? 'com.sukisu.nova';
          _addLog('[INFO] 从已安装管理器获取 ksud：$managerPackage');
          final ksudResult = await _shell.run(
            "if [ -x /system/bin/su ]; then "
            "/system/bin/su -c \"sh $engineDir/ksud_from_manager.sh '$managerPackage' $engineDir/ksud\"; "
            "else sh $engineDir/ksud_from_manager.sh '$managerPackage' $engineDir/ksud; fi",
            timeout: const Duration(seconds: 20),
          );
          if (ksudResult.stdout.trim().isNotEmpty) {
            _addLog('[INFO] ksud 获取输出：${compactText(ksudResult.stdout, max: 400)}',
                level: LogLevel.info);
          }
          _addLog(
            ksudResult.success
                ? '[OK] ksud 已从管理器获取'
                : '[ERROR] ksud 获取失败：${ksudResult.error ?? ksudResult.stderr.trim()}',
            level: ksudResult.success ? LogLevel.success : LogLevel.error,
          );
        }
      } else {
        _addLog('[INFO] 部署 railgun 运行文件到 $engineDir...');
        final prepared = await _shell.prepareEngine();
        if (prepared['success'] != true) {
          _addLog('[ERROR] 部署失败：${prepared['error'] ?? '未知错误'}',
              level: LogLevel.error);
        } else {
          _addLog('[OK] 运行文件部署完成', level: LogLevel.success);
          _lastDoneOk = false;
          await _prefs.setBool(_lastDonePrefsKey, false);
          final managerPackage = manager?.package ?? 'com.sukisu.nova';
          _addLog('[INFO] 启动 CVE-2026-99235 利用链（管理器：$managerPackage）...');
          final launch = await _shell.run(
            "MGR='$managerPackage' KMI=$engineKmi sh $engineDir/run.sh",
            timeout: const Duration(seconds: 30),
          );
          if (!launch.success) {
            _addLog('[ERROR] 启动利用链失败：${launch.error ?? launch.stderr.trim()}',
                level: LogLevel.error);
          } else {
            _addLog('[INFO] 利用链已启动，等待 DONE 标记...');
            await _waitForChain();
          }
        }
      }

      checks = await _runVerification(allowCachedDone: alreadyRooted);
      success = checks.length == 5 && checks.values.every((value) => value);

      if (success) {
        _addLog('[SUCCESS] 越狱成功', level: LogLevel.success);
        _lastDoneOk = true;
        await _prefs.setBool(_lastDonePrefsKey, true);
        await _runPostActions(manager);
      } else {
        final failed = checks.entries
            .where((entry) => !entry.value)
            .map((entry) => entry.key)
            .toList();
        _addLog('[ERROR] 越狱失败${failed.isEmpty ? '' : '：未通过 ${failed.join(', ')}'}',
            level: LogLevel.error);
        _addLog('[INFO] 越狱未成功，跳过临时目录清理与自动打开管理器');
      }
    } catch (e) {
      _addLog('[ERROR] 流程异常：$e', level: LogLevel.error);
      _addLog('[INFO] 越狱未成功，跳过临时目录清理与自动打开管理器');
      success = false;
    }

    await _recordHistory(
      startedAt: startedAt,
      manager: manager,
      success: success,
      checks: checks,
    );
    jailbreaking = false;
    _currentRunLogs = [];
    notifyListeners();
  }
}

class _LogCursor {
  _LogCursor(this.source);

  final String source;
  String lastText = '';
  String pending = '';
}

class EngineSnapshot {
  final String done;
  final String runLog;
  final String chainLog;

  const EngineSnapshot({
    required this.done,
    required this.runLog,
    required this.chainLog,
  });
}
