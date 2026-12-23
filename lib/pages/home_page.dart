import 'package:material_ui/material_ui.dart';

import '../models/history_entry.dart';
import '../models/shizuku_status.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../services/manager_service.dart';
import '../widgets/app_card.dart';
import '../widgets/info_dialog.dart';
import 'extended_features_page.dart';
import 'manual_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: app.refreshHome,
        color: AppColors.electricBlue,
        backgroundColor: Colors.white,
        displacement: 24,
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
              children: [
                _ShizukuStatusCard(app: app),
                const SizedBox(height: 14),
                _OneClickCard(app: app),
                const SizedBox(height: 14),
                _FeatureMenuCard(app: app),
                const SizedBox(height: 14),
                _DeviceInfoCard(app: app),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShizukuStatusCard extends StatelessWidget {
  const _ShizukuStatusCard({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final status = app.shizuku;
    final authorized = status.authorized;
    final cardColor =
        authorized ? AppColors.successBackground : AppColors.errorBackground;
    final accent = authorized ? AppColors.success : AppColors.error;
    final title = authorized ? 'Shizuku 已授权' : 'Shizuku 未授权';
    final subtitle = authorized
        ? '已连接到 Shizuku，可尝试越狱'
        : '请先完成 Shizuku 授权并授予权限';

    String? detail;
    Color? detailColor;
    if (!authorized) {
      detail = app.shizukuChecking ? '状态：正在检测...' : status.detailText;
      detailColor = AppColors.error;
    } else if (status.needsShellBackendWarning) {
      detail = '当前后端 UID 为 ${status.backendUid}，越狱需要 shell (2000)';
      detailColor = AppColors.chestnut;
    }

    return AppCard(
      color: cardColor,
      borderColor: authorized
          ? AppColors.electricBlue.withValues(alpha: 0.22)
          : AppColors.error.withValues(alpha: 0.16),
      boxShadow: [
        BoxShadow(
          color: (authorized ? AppColors.electricBlue : AppColors.error)
              .withValues(alpha: 0.10),
          blurRadius: 26,
          offset: const Offset(0, 10),
        ),
      ],
      onTap: () => _onTap(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
                if (detail != null && detail.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    detail,
                    style: TextStyle(
                      color: detailColor ?? AppColors.textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          _StatusCircle(accent: accent, authorized: authorized),
        ],
      ),
    );
  }

  Future<void> _onTap(BuildContext context) async {
    if (app.shizukuChecking) return;
    final status = app.shizuku;
    if (status.state == ShizukuState.unknown) {
      await app.refreshShizuku();
      return;
    }
    if (status.state == ShizukuState.notInstalled) {
      await showInfoDialog(
        context,
        title: '未安装 Shizuku',
        message: '请先安装 Shizuku，并通过无线调试或 ADB 启动它，然后回到本应用重新检测并授权。',
      );
      return;
    }
    if (!status.binderAlive) {
      await showInfoDialog(
        context,
        title: 'Shizuku 未运行',
        message: '请先启动 Shizuku（无线调试或 ADB），等待通知显示 Shizuku 正在运行后，再回到本应用点击卡片重新检测。',
      );
      return;
    }
    if (!status.permissionGranted) {
      if (status.shouldShowRationale) {
        await showInfoDialog(
          context,
          title: 'Shizuku 权限被拒绝',
          message: '你之前选择了不再询问。请到 Shizuku 应用中重新允许 Railgun 的访问权限，或重启 Shizuku 后再回到这里点击卡片。',
        );
        return;
      }
      showAppSnackBar(context, '请在 Shizuku 的弹窗中允许 Railgun 访问');
      final granted = await app.requestShizukuPermission();
      if (!context.mounted) return;
      if (!granted) {
        showAppSnackBar(context, 'Shizuku 授权未完成');
      }
      return;
    }
    await app.refreshShizuku();
  }
}

class _StatusCircle extends StatelessWidget {
  const _StatusCircle({required this.accent, required this.authorized});

  final Color accent;
  final bool authorized;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: accent, width: 3),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(
        authorized ? Icons.check_rounded : Icons.close_rounded,
        color: accent,
        size: 28,
      ),
    );
  }
}

class _OneClickCard extends StatelessWidget {
  const _OneClickCard({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final running = app.jailbreaking;
    return AppCard(
      onTap: () => _onTap(context),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      child: Row(
        children: [
          const Text(
            '一键越狱',
            style: TextStyle(
              color: AppColors.electricBlue,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          const Spacer(),
          if (running) ...[
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: AppColors.electricBlue,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Icon(
            Icons.chevron_right_rounded,
            color: running ? AppColors.electricBlue : AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  Future<void> _onTap(BuildContext context) async {
    if (app.jailbreaking) return;
    final status = app.shizuku;
    if (status.state == ShizukuState.unknown) {
      await app.refreshShizuku();
      if (!context.mounted) return;
      if (!app.shizuku.authorized) {
        await _promptForShizuku(context);
      } else {
        showAppSnackBar(context, 'Shizuku 状态已刷新，请再次点击一键越狱');
      }
      return;
    }
    if (!status.authorized) {
      await _promptForShizuku(context);
      return;
    }
    if (status.backendUid != null && status.backendUid != 2000) {
      await showInfoDialog(
        context,
        title: 'Shizuku 后端不匹配',
        message: '当前 Shizuku 后端 UID 为 ${status.backendUid}。本工具的 CVE-2026-99235 链需要以 shell（UID 2000）身份运行，请通过无线调试或 ADB 启动 Shizuku 后重试。',
      );
      return;
    }
    await app.startJailbreak();
  }

  Future<void> _promptForShizuku(BuildContext context) async {
    final status = app.shizuku;
    switch (status.state) {
      case ShizukuState.notInstalled:
        await showInfoDialog(
          context,
          title: '请先安装 Shizuku',
          message: '一键越狱依赖 Shizuku。请安装 Shizuku 并通过无线调试或 ADB 启动它，再回到本应用授权。',
        );
        break;
      case ShizukuState.notRunning:
        await showInfoDialog(
          context,
          title: '请先启动 Shizuku',
          message: 'Shizuku 当前未运行。请通过无线调试或 ADB 启动 Shizuku，确认通知显示它正在运行后再回来授权。',
        );
        break;
      case ShizukuState.notAuthorized:
        if (status.shouldShowRationale) {
          await showInfoDialog(
            context,
            title: '需要 Shizuku 授权',
            message: 'Shizuku 权限之前被拒绝。请在 Shizuku 应用中重新允许 Railgun 访问，或重启 Shizuku 后再试。',
          );
        } else {
          await showInfoDialog(
            context,
            title: '需要 Shizuku 授权',
            message: '一键越狱需要先允许 Railgun 使用 Shizuku。点击“去授权”，在 Shizuku 弹窗中允许后，再回来点击一键越狱。',
            confirmLabel: '去授权',
            cancelLabel: '取消',
            onConfirm: () async {
              final granted = await app.requestShizukuPermission();
              if (context.mounted && granted) {
                showAppSnackBar(context, 'Shizuku 已授权，可以点击一键越狱');
              }
            },
          );
        }
        break;
      case ShizukuState.unknown:
        await app.refreshShizuku();
        break;
      case ShizukuState.authorized:
        break;
    }
  }
}

class _FeatureMenuCard extends StatelessWidget {
  const _FeatureMenuCard({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final manager = app.selectedManager;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _MenuRow(
            title: 'ROOT管理器',
            trailing: _ChevronValue(
              value: manager?.name ?? '未检测到',
            ),
            onTap: () => _pickManager(context),
          ),
          const Divider(height: 1, indent: 18, endIndent: 18),
          _MenuRow(
            title: '拓展功能',
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondary,
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ExtendedFeaturesPage(app: app),
                ),
              );
            },
          ),
          const Divider(height: 1, indent: 18, endIndent: 18),
          _MenuRow(
            title: '使用手册',
            subtitle: '首次使用、功能说明与异常处理',
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondary,
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ManualPage()),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickManager(BuildContext context) async {
    if (app.managers.isEmpty) {
      showAppSnackBar(context, '未检测到已安装的 ROOT 管理器');
      return;
    }
    final selected = await showModalBottomSheet<ManagerInfo>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  '选择 ROOT 管理器',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '用于越狱流程的 --package-name 与自动打开目标',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 12),
                ...app.managers.map((manager) {
                  final active =
                      app.selectedManager?.package == manager.package;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: active
                            ? AppColors.electricBlue.withValues(alpha: 0.12)
                            : AppColors.cream,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.shield_rounded,
                        size: 20,
                        color: active
                            ? AppColors.electricBlue
                            : AppColors.chestnut,
                      ),
                    ),
                    title: Text(
                      manager.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: active
                            ? AppColors.electricBlue
                            : AppColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      manager.package,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                    trailing: active
                        ? const Icon(Icons.check_circle_rounded,
                            color: AppColors.electricBlue)
                        : const Icon(Icons.chevron_right_rounded,
                            color: AppColors.textSecondary),
                    onTap: () => Navigator.of(context).pop(manager),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
    if (selected != null) {
      await app.selectManager(selected);
    }
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.title,
    required this.trailing,
    this.subtitle,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: AppColors.electricBlue.withValues(alpha: 0.06),
      highlightColor: AppColors.electricBlue.withValues(alpha: 0.03),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        child: Row(
          children: [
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
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _ChevronValue extends StatelessWidget {
  const _ChevronValue({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 132),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 1),
        const Icon(
          Icons.chevron_right_rounded,
          color: AppColors.textSecondary,
        ),
      ],
    );
  }
}

class _DeviceInfoCard extends StatelessWidget {
  const _DeviceInfoCard({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final device = app.device;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '设备信息',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.creamBorder),
                ),
                child: const Text(
                  '自动检测',
                  style: TextStyle(
                    color: AppColors.chestnut,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _DeviceRow(
            label: '内核版本',
            value: device.show(device.kernelVersion),
          ),
          const Divider(height: 1),
          const _DeviceRow(
            label: '漏洞利用方式',
            value: kCveId,
            valueColor: AppColors.electricBlueDark,
            bold: true,
          ),
          const Divider(height: 1),
          _DeviceRow(
            label: '设备型号',
            value: device.show(device.deviceModel),
          ),
          const Divider(height: 1),
          _DeviceRow(
            label: '系统指纹',
            value: device.show(device.systemFingerprint),
            monospace: true,
            valueSize: 12.5,
          ),
          const Divider(height: 1),
          _DeviceRow(
            label: 'SELinux 状态',
            value: device.show(device.selinuxStatus),
          ),
        ],
      ),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.label,
    required this.value,
    this.monospace = false,
    this.valueSize = 14.5,
    this.valueColor,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool monospace;
  final double valueSize;
  final Color? valueColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? AppColors.textPrimary,
              fontSize: valueSize,
              height: 1.3,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontFamily: monospace ? 'monospace' : null,
            ),
          ),
        ],
      ),
    );
  }
}
