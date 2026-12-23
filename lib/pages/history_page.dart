import 'package:material_ui/material_ui.dart';

import '../models/history_entry.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../util/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/pill.dart';
import 'history_detail_page.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Row(
                  children: [
                    Text(
                      '历史',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
              if (app.history.isEmpty)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 110),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: AppColors.cream,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.creamBorder),
                            ),
                            child: const Icon(
                              Icons.history_rounded,
                              color: AppColors.chestnut,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '暂无历史记录',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            '每次一键越狱的判定结果会保存在这里',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                    itemCount: app.history.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final entry = app.history[index];
                      return _HistoryCard(
                        entry: entry,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => HistoryDetailPage(entry: entry),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry, required this.onTap});

  final HistoryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final statusColor = entry.success ? AppColors.success : AppColors.error;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
      radius: 19,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  entry.managerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                entry.success ? '成功' : '失败',
                style: TextStyle(
                  color: statusColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                entry.durationLabel,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 1),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                entry.cve,
                style: const TextStyle(
                  color: AppColors.chestnut,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  formatDateTime(entry.timestamp),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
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
                maxWidth: 150,
              ),
              Pill(
                text: entry.kernelVersion,
                backgroundColor: const Color(0xFFDDF4FF),
                foregroundColor: AppColors.electricBlueDark,
                maxWidth: 180,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
