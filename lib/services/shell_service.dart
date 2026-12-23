import 'package:flutter/services.dart';

class ShellCommandResult {
  final bool success;
  final int? exitCode;
  final String stdout;
  final String stderr;
  final bool timedOut;
  final String? error;

  const ShellCommandResult({
    required this.success,
    required this.stdout,
    required this.stderr,
    this.exitCode,
    this.timedOut = false,
    this.error,
  });

  factory ShellCommandResult.failure(String message) =>
      ShellCommandResult(success: false, stdout: '', stderr: '', error: message);

  factory ShellCommandResult.fromMap(Map<dynamic, dynamic>? raw) {
    final map = raw ?? const <dynamic, dynamic>{};
    return ShellCommandResult(
      success: map['success'] == true,
      exitCode: (map['exitCode'] as num?)?.toInt(),
      stdout: map['stdout'] as String? ?? '',
      stderr: map['stderr'] as String? ?? '',
      timedOut: map['timedOut'] == true,
      error: map['error'] as String?,
    );
  }
}

class ShellService {
  static const MethodChannel _channel = MethodChannel('stellar/shell');

  Future<ShellCommandResult> run(
    String command, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('runCommand', {
        'command': command,
        'timeoutMs': timeout.inMilliseconds,
      });
      if (raw is Map) {
        return ShellCommandResult.fromMap(Map<dynamic, dynamic>.from(raw));
      }
      return ShellCommandResult.failure('invalid shell response');
    } on PlatformException catch (e) {
      return ShellCommandResult.failure(e.message ?? e.code);
    } catch (e) {
      return ShellCommandResult.failure(e.toString());
    }
  }

  Future<Map<String, dynamic>> prepareEngine() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('prepareEngine');
      if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
      return {'success': false, 'error': 'invalid prepare response'};
    } on PlatformException catch (e) {
      return {'success': false, 'error': e.message ?? e.code};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }
}
