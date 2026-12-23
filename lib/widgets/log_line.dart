import 'package:material_ui/material_ui.dart';

import '../models/log_entry.dart';
import '../theme/app_colors.dart';
import '../util/formatters.dart';

Color terminalLogColor(LogLevel level) {
  return switch (level) {
    LogLevel.info => AppColors.terminalInfo,
    LogLevel.success => AppColors.terminalSuccess,
    LogLevel.warn => AppColors.terminalWarning,
    LogLevel.error => AppColors.terminalError,
    LogLevel.engine => const Color(0xFFB8D6EF),
    LogLevel.chain => const Color(0xFF9CC9E8),
  };
}

class LogLine extends StatelessWidget {
  const LogLine({super.key, required this.entry, this.showTime = true});

  final LogEntry entry;
  final bool showTime;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showTime) ...[
            Text(
              formatClock(entry.time),
              style: const TextStyle(
                color: AppColors.terminalMuted,
                fontFamily: 'monospace',
                fontSize: 10.5,
                height: 1.45,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              entry.message,
              style: TextStyle(
                color: terminalLogColor(entry.level),
                fontFamily: 'monospace',
                fontSize: 11.8,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
