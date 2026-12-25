import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:railgun/state/app_state.dart';

class _ShellResponder {
  _ShellResponder({
    required this.rooted,
    required this.doneOk,
  });

  bool rooted;
  final bool doneOk;
  final String runLog = '== prep\nRECLAIM=ok';
  final String chainLog = 'CHAIN-OK';
  final List<String> commands = [];

  Map<String, Object?> _ok(String out) => {
        'success': true,
        'exitCode': 0,
        'stdout': out,
        'stderr': '',
        'timedOut': false,
        'error': null,
      };

  Map<String, Object?> _missing() => {
        'success': false,
        'exitCode': 1,
        'stdout': '',
        'stderr': '',
        'timedOut': false,
        'error': null,
      };

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'prepareEngine') {
      return {'success': true};
    }
    final args = call.arguments is Map ? call.arguments as Map : const {};
    final command = args['command'] as String? ?? '';
    commands.add(command);

    if (command.contains('run.sh')) {
      rooted = true;
      return _ok('chain launched\n');
    }
    if (command.contains('__RUN__')) {
      return _ok(
        '${doneOk ? 'ok' : ''}\n\n__RUN__\n$runLog\n\n__CHAIN__\n$chainLog',
      );
    }
    if (command.contains('ksud debug info')) {
      return _ok('lkm: true\nruntime_mode: late-load\n');
    }
    if (command.contains('ksud_from_manager.sh')) {
      return _ok('ksud=/data/local/tmp/ek99235/ksud source=/data/app/test/lib/arm64/libmanager.so size=123\n');
    }
    if (command.contains('monkey -p ')) {
      return _ok('monkey done\n');
    }
    if (command == '/system/bin/su -c id 2>&1') {
      return _ok('uid=0(root) gid=0(root) groups=0(root) context=u:r:ksu:s0\n');
    }
    if (command == 'getenforce') {
      return _ok('Enforcing\n');
    }
    if (command == 'cat /proc/modules') {
      return _ok(rooted
          ? 'kernelsu 12345 0 - Live 0x0000000000000000\n'
          : 'other_module 1 0 - Live 0x0\n');
    }
    if (command == 'cat /data/local/tmp/ek99235/DONE 2>/dev/null') {
      return doneOk ? _ok('ok\n') : _missing();
    }
    if (command == 'rm -rf /data/local/tmp/ek99235') {
      return _ok('');
    }
    return _ok('');
  }
}

class _Harness {
  _Harness({
    required bool initiallyRooted,
    required bool doneOk,
    Map<String, Object?>? prefs,
  })  : shell = _ShellResponder(rooted: initiallyRooted, doneOk: doneOk),
        prefs = prefs ?? <String, Object?>{
          'cleanup_after_success': true,
          'open_manager_after_success': false,
        };

  final _ShellResponder shell;
  final Map<String, Object?> prefs;

  void install() {
    const shizuku = MethodChannel('stellar/shizuku');
    const device = MethodChannel('stellar/device_info');
    const managers = MethodChannel('stellar/managers');
    const prefsChannel = MethodChannel('stellar/prefs');
    const shellChannel = MethodChannel('stellar/shell');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(shizuku, (call) async {
      switch (call.method) {
        case 'checkShizukuStatus':
          return {
            'status': 'authorized',
            'installed': true,
            'binderAlive': true,
            'permissionGranted': true,
            'version': 13,
            'backendUid': 2000,
            'shouldShowRationale': false,
          };
        case 'requestShizukuPermission':
          return true;
        default:
          return null;
      }
    });
    messenger.setMockMethodCallHandler(device, (call) async {
      return switch (call.method) {
        'getKernelVersion' => '6.12.81-test',
        'getDeviceModel' => 'V2505A',
        'getSystemFingerprint' => 'TEST/fingerprint',
        'getSelinuxStatus' => '强制执行 (Enforcing)',
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(managers, (call) async {
      return [
        {'package': 'com.sukisu.nova', 'name': 'SukiSU Nova'},
      ];
    });
    messenger.setMockMethodCallHandler(prefsChannel, (call) async {
      final args = call.arguments is Map ? call.arguments as Map : const {};
      final key = args['key'] as String? ?? '';
      switch (call.method) {
        case 'getBool':
          return prefs[key] is bool
              ? prefs[key]
              : (args['default'] as bool? ?? false);
        case 'setBool':
          prefs[key] = args['value'];
          return true;
        case 'getString':
          return prefs[key] is String
              ? prefs[key]
              : (args['default'] as String? ?? '');
        case 'setString':
          prefs[key] = args['value'];
          return true;
        default:
          return null;
      }
    });
    messenger.setMockMethodCallHandler(shellChannel, (call) async {
      if (call.method == 'prepareEngine') {
        return shell.handle(call);
      }
      if (call.method == 'runCommand') {
        return shell.handle(call);
      }
      return null;
    });
  }

  Future<void> dispose() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final channel in const [
      MethodChannel('stellar/shizuku'),
      MethodChannel('stellar/device_info'),
      MethodChannel('stellar/managers'),
      MethodChannel('stellar/prefs'),
      MethodChannel('stellar/shell'),
    ]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fresh chain success: logs checks, opens post actions, records history', () async {
    final harness = _Harness(initiallyRooted: false, doneOk: true);
    harness.install();
    addTearDown(harness.dispose);

    final state = AppState();
    await state.initialize();
    expect(state.shizuku.authorized, isTrue);
    expect(state.device.deviceModel, 'V2505A');
    expect(state.selectedManager?.name, 'SukiSU Nova');

    await state.startJailbreak();

    expect(state.jailbreaking, isFalse);
    expect(state.history, hasLength(1));
    final entry = state.history.single;
    expect(entry.success, isTrue);
    expect(entry.managerName, 'SukiSU Nova');
    expect(entry.deviceModel, 'V2505A');
    expect(entry.kernelVersion, '6.12.81-test');
    expect(entry.checks, hasLength(5));
    expect(entry.checks.values.every((passed) => passed), isTrue);
    expect(entry.logs.any((l) => l.message.contains('[SUCCESS] 越狱成功')), isTrue);
    expect(
      entry.logs.any((l) => l.message.contains('[INFO] Checking /proc/modules for kernelsu...')),
      isTrue,
    );
    expect(
      entry.logs.any((l) => l.message.contains('[INFO] Running /system/bin/su -c id...')),
      isTrue,
    );
    expect(entry.logs.any((l) => l.message.contains('[INFO] Running getenforce...')), isTrue);
    expect(entry.logs.any((l) => l.message.contains('[INFO] Running ksud debug info...')), isTrue);
    expect(entry.logs.any((l) => l.message.contains('[INFO] Checking DONE=ok...')), isTrue);
    expect(entry.logs.any((l) => l.message == '[ENGINE] RECLAIM=ok'), isTrue);
    expect(entry.logs.any((l) => l.message == '[CHAIN] CHAIN-OK'), isTrue);
    expect(
      harness.shell.commands.any((c) =>
          c.contains("MGR='com.sukisu.nova'") &&
          c.contains('KMI=android16-6.12') &&
          c.contains('run.sh')),
      isTrue,
    );
    expect(harness.shell.commands.any((c) => c == 'rm -rf /data/local/tmp/ek99235'), isTrue);
    expect(harness.shell.commands.any((c) => c.contains('monkey -p ')), isFalse);
    expect((harness.prefs['history_v1'] as String?)?.contains('SukiSU Nova'), isTrue);
  });

  test('already rooted uses cached DONE and succeeds', () async {
    final harness = _Harness(
      initiallyRooted: true,
      doneOk: false,
      prefs: {
        'cleanup_after_success': true,
        'open_manager_after_success': false,
        'last_done_ok': true,
      },
    );
    harness.install();
    addTearDown(harness.dispose);

    final state = AppState();
    await state.initialize();
    await state.startJailbreak();

    final entry = state.history.single;
    expect(entry.success, isTrue);
    expect(entry.checks['done'], isTrue);
    expect(entry.logs.any((l) => l.message.contains('使用上次成功验证缓存')), isTrue);
    expect(entry.logs.any((l) => l.message.contains('跳过 CVE-2026-99235 利用链')), isTrue);
    expect(harness.shell.commands.any((c) => c.contains('run.sh')), isFalse);
    expect(
      harness.shell.commands.any((c) => c.contains('ksud_from_manager.sh')),
      isTrue,
    );
    expect(harness.shell.commands.any((c) => c == 'rm -rf /data/local/tmp/ek99235'), isTrue);
  });

  test('auto-open manager defaults to enabled', () async {
    final harness = _Harness(
      initiallyRooted: false,
      doneOk: true,
      prefs: <String, Object?>{
        'cleanup_after_success': true,
      },
    );
    harness.install();
    addTearDown(harness.dispose);

    final state = AppState();
    await state.initialize();
    expect(state.openManagerAfterSuccess, isTrue);

    await state.startJailbreak();

    expect(state.history.single.success, isTrue);
    expect(harness.shell.commands.any((c) => c.contains('monkey -p ')), isTrue);
  });

  test('failed verification skips cleanup and auto-open and records failure', () async {
    final harness = _Harness(initiallyRooted: true, doneOk: false);
    harness.install();
    addTearDown(harness.dispose);

    final state = AppState();
    await state.initialize();
    await state.startJailbreak();

    final entry = state.history.single;
    expect(entry.success, isFalse);
    expect(entry.checks['done'], isFalse);
    expect(entry.checks['kernelsu'], isTrue);
    expect(entry.logs.any((l) => l.message.contains('[ERROR] 越狱失败')), isTrue);
    expect(entry.logs.any((l) => l.message.contains('跳过临时目录清理与自动打开管理器')), isTrue);
    expect(harness.shell.commands.any((c) => c == 'rm -rf /data/local/tmp/ek99235'), isFalse);
    expect(harness.shell.commands.any((c) => c.contains('monkey -p ')), isFalse);
  });
}
