import 'package:material_ui/material_ui.dart';

import '../models/history_entry.dart';
import '../theme/app_colors.dart';
import '../util/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/log_line.dart';
import '../widgets/pill.dart';
import '../widgets/secondary_header.dart';

class HistoryDetailPage extends StatelessWidget {
  const HistoryDetailPage({super.key, required this.entry});

  final HistoryEntry entry;

  static const Map<String, String> _checkLabels = {
    'kernelsu': '/proc/modules 包含 kernelsu',
    'su': '/system/bin/su -c id',
    'getenforce': 'getenforce = Enforcing',
    'ksud': 'ksud debug info',
    'done': 'DONE=ok',
  };

  @override
  Widget build(BuildContext context) {
    final statusColor = entry.success ? AppColors.success : AppColors.error;
    return SecondaryPageScaffold(
      title: '历史详情',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
        children: [
          AppCard(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.managerName,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      entry.success ? '成功' : '失败',
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  entry.cve,
                  style: const TextStyle(
                    color: AppColors.chestnut,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatDateTime(entry.timestamp),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Pill(
                      text: entry.deviceModel,
                      backgroundColor: AppColors.electricBlue,
                      foregroundColor: Colors.white,
                      maxWidth: 160,
                    ),
                    Pill(
                      text: entry.kernelVersion,
                      backgroundColor: const Color(0xFFDDF4FF),
                      foregroundColor: AppColors.electricBlueDark,
                      maxWidth: 190,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 10),
                _SummaryLine(label: '耗时', value: formatDuration(entry.durationMs)),
                _SummaryLine(
                  label: '清理临时目录',
                  value: entry.cleanupAfterSuccess ? '已开启' : '未开启',
                ),
                _SummaryLine(
                  label: '自动打开管理器',
                  value: entry.openManagerAfterSuccess ? '已开启' : '未开启',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '越狱判定',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (entry.checks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '该记录没有判定明细',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  )
                else
                  ..._checkLabels.entries.map((item) {
                    final value = entry.checks[item.key];
                    return _CheckLine(label: item.value, passed: value);
                  }),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text(
                '运行日志',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${entry.logs.length} 行',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              decoration: BoxDecoration(
                color: AppColors.terminalBackground,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.electricBlue.withValues(alpha: 0.18),
                ),
              ),
              child: entry.logs.isEmpty
                  ? const Text(
                      '暂无日志',
                      style: TextStyle(
                        color: AppColors.terminalMuted,
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final log in entry.logs) LogLine(entry: log),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '日志按原始顺序保存，包含 [INFO]、[OK]、[ERROR]、[SUCCESS]、[ENGINE]、[CHAIN] 等标记。',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckLine extends StatelessWidget {
  const _CheckLine({required this.label, required this.passed});

  final String label;
  final bool? passed;

  @override
  Widget build(BuildContext context) {
    final color = passed == true
        ? AppColors.success
        : passed == false
            ? AppColors.error
            : AppColors.textSecondary;
    final icon = passed == true
        ? Icons.check_circle_rounded
        : passed == false
            ? Icons.cancel_rounded
            : Icons.help_rounded;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            passed == true
                ? '通过'
                : passed == false
                    ? '未通过'
                    : '未记录',
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
