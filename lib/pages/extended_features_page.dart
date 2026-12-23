import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../widgets/app_card.dart';
import '../widgets/secondary_header.dart';

class ExtendedFeaturesPage extends StatelessWidget {
  const ExtendedFeaturesPage({super.key, required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    return SecondaryPageScaffold(
      title: '拓展功能',
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final managerName = app.selectedManager?.name ?? '当前 ROOT 管理器';
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
            children: [
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _ToggleRow(
                      icon: Icons.folder_delete_rounded,
                      title: '越狱后清理临时目录',
                      subtitle: '删除 /data/local/tmp/ek99235',
                      value: app.cleanupAfterSuccess,
                      onChanged: app.setCleanupAfterSuccess,
                    ),
                    const Divider(height: 1, indent: 18, endIndent: 18),
                    _ToggleRow(
                      icon: Icons.open_in_new_rounded,
                      title: '越狱后自动打开管理器',
                      subtitle: '通过 Shell 启动 $managerName',
                      value: app.openManagerAfterSuccess,
                      onChanged: app.setOpenManagerAfterSuccess,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.creamBorder),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.bolt_rounded,
                      color: AppColors.chestnut,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '以上动作仅在越狱判定成功后执行；开关状态会自动保存。失败时不会清理目录，也不会自动打开管理器。',
                        style: TextStyle(
                          color: AppColors.chestnutDark,
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      splashColor: AppColors.electricBlue.withValues(alpha: 0.06),
      highlightColor: AppColors.electricBlue.withValues(alpha: 0.03),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.cream,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.chestnut, size: 21),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: AppColors.electricBlue,
              activeTrackColor: AppColors.electricBlue.withValues(alpha: 0.35),
              inactiveThumbColor: Colors.white,
              inactiveTrackColor: AppColors.switchOff,
              trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
            ),
          ],
        ),
      ),
    );
  }
}
