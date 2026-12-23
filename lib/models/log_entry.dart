enum LogLevel { info, success, warn, error, engine, chain }

class LogEntry {
  final DateTime time;
  final LogLevel level;
  final String message;

  const LogEntry({required this.time, required this.level, required this.message});

  Map<String, dynamic> toJson() => {
        'time': time.toIso8601String(),
        'level': level.name,
        'message': message,
      };

  factory LogEntry.fromJson(Map<String, dynamic> json) {
    final levelName = json['level'] as String? ?? 'info';
    final level = LogLevel.values.firstWhere(
      (e) => e.name == levelName,
      orElse: () => LogLevel.info,
    );
    return LogEntry(
      time: DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now(),
      level: level,
      message: json['message'] as String? ?? '',
    );
  }
}
