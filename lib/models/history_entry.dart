import 'log_entry.dart';

const String kCveId = 'CVE-2026-99235';

class HistoryEntry {
  final String id;
  final String managerName;
  final String managerPackage;
  final String cve;
  final DateTime timestamp;
  final String deviceModel;
  final String kernelVersion;
  final bool success;
  final int durationMs;
  final Map<String, bool> checks;
  final List<LogEntry> logs;
  final bool cleanupAfterSuccess;
  final bool openManagerAfterSuccess;

  const HistoryEntry({
    required this.id,
    required this.managerName,
    required this.managerPackage,
    required this.cve,
    required this.timestamp,
    required this.deviceModel,
    required this.kernelVersion,
    required this.success,
    required this.durationMs,
    required this.checks,
    required this.logs,
    required this.cleanupAfterSuccess,
    required this.openManagerAfterSuccess,
  });

  String get durationLabel => '${(durationMs / 1000).toStringAsFixed(1)}s';

  Map<String, dynamic> toJson() => {
        'id': id,
        'managerName': managerName,
        'managerPackage': managerPackage,
        'cve': cve,
        'timestamp': timestamp.toIso8601String(),
        'deviceModel': deviceModel,
        'kernelVersion': kernelVersion,
        'success': success,
        'durationMs': durationMs,
        'checks': checks,
        'logs': logs.map((e) => e.toJson()).toList(),
        'cleanupAfterSuccess': cleanupAfterSuccess,
        'openManagerAfterSuccess': openManagerAfterSuccess,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    final logs = <LogEntry>[];
    final rawLogs = json['logs'];
    if (rawLogs is List) {
      for (final item in rawLogs) {
        if (item is Map) {
          logs.add(LogEntry.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final checks = <String, bool>{};
    final rawChecks = json['checks'];
    if (rawChecks is Map) {
      rawChecks.forEach((key, value) {
        if (value is bool) checks[key.toString()] = value;
      });
    }
    return HistoryEntry(
      id: json['id'] as String? ?? '',
      managerName: json['managerName'] as String? ?? '未检测到管理器',
      managerPackage: json['managerPackage'] as String? ?? '',
      cve: json['cve'] as String? ?? kCveId,
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
      deviceModel: json['deviceModel'] as String? ?? '未获取到',
      kernelVersion: json['kernelVersion'] as String? ?? '未获取到',
      success: json['success'] == true,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      checks: checks,
      logs: logs,
      cleanupAfterSuccess: json['cleanupAfterSuccess'] == true,
      openManagerAfterSuccess: json['openManagerAfterSuccess'] == true,
    );
  }
}
