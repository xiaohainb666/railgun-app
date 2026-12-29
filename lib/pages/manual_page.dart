import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../widgets/app_card.dart';
import '../widgets/secondary_header.dart';

class ManualPage extends StatelessWidget {
  const ManualPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPageScaffold(
      title: '使用手册',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
        children: [
          AppCard(
            color: AppColors.cream,
            borderColor: AppColors.creamBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.chestnut,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      '使用前须知',
                      style: TextStyle(
                        color: AppColors.chestnutDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  '本工具仅用于你拥有或已获明确授权的设备。它通过 CVE-2026-99235 获得临时 root，重启后自动失效；不会刷写 boot、system、vendor 或 vbmeta 分区。错误的内核偏移或竞态失败可能导致 panic 或重启，请确保设备数据已备份。',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _ManualSection(
            icon: Icons.power_settings_new_rounded,
            title: '1. Shizuku 授权说明',
            children: [
              _Paragraph(
                'Shizuku 是本工具执行 shell 命令的来源。首页顶部卡片会根据真实状态显示绿色对勾或红色叉号：',
              ),
              _Bullet(
                '绿色对勾（浅绿色卡片）：Shizuku 已运行，且已授予 Railgun 权限，可以尝试越狱。标题显示“Shizuku 已授权”。',
              ),
              _Bullet(
                '红色叉号（浅红色卡片）：Shizuku 未授权。标题显示“Shizuku 未授权”，副标题提示先完成授权；卡片下方会进一步显示未安装、未运行或尚未授权。',
              ),
              _Bullet(
                '使用步骤：安装 Shizuku → 通过无线调试或 ADB 启动 Shizuku → 回到本应用 → 点击状态卡片或下拉刷新重新检测 → 在 Shizuku 弹窗中允许 Railgun 访问。',
              ),
              _Bullet(
                '如果之前拒绝并选择了不再询问，Shizuku 不会再次弹窗；请到 Shizuku 应用中重新允许 Railgun，或重启 Shizuku 后重试。',
              ),
              _Bullet(
                '一键越狱需要 Shizuku 以 shell（UID 2000）身份运行。若卡片提示后端 UID 不是 2000（例如通过 root 启动），请改用无线调试或 ADB 启动 Shizuku。',
              ),
              _Paragraph(
                '点击状态卡片会重新检测授权；下拉首页可同时刷新 Shizuku 与设备信息。授权状态变化时卡片会自动切换。',
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _ManualSection(
            icon: Icons.bolt_rounded,
            title: '2. 一键越狱流程与 CVE-2026-99235',
            children: [
              _Paragraph(
                '漏洞编号为 CVE-2026-99235。它利用 tracefs hist 触发器的 field_var_hist 生命周期问题，把释放后的对象重占为伪造的 trace_event_file，从而通过 tracepoint 静态调用完成一次受控的 8 字节内核写入；随后写入伪造 cred，并借助 ksud 以 late-load 方式加载 kernelsu 模块。',
              ),
              _Bullet(
                '点击首页“一键越狱”后，应用会先检查 Shizuku 授权与后端身份，然后把内置的 railgun、ksud_bind、ksud_from_manager.sh、chain.sh、run.sh、check_uhid.sh，以及 profiles/、maps/ 下的三套内核文件部署到 /data/local/tmp/ek99235。ksud 不再随包附带，改为从已安装管理器的安装目录 lib/arm64/ 下选择最大的 .so 文件获取，不再依赖固定库名。',
              ),
              _Bullet(
                '应用以 shell 身份启动利用链并读取引擎与 chain 的实时日志；利用链完成后，会依次执行五项成功判定（见下一节）。',
              ),
              _Bullet(
                '判定成功后，应用写入“越狱成功”日志并保存历史记录；再根据拓展功能中的开关，执行临时目录清理和自动打开管理器。判定失败时不会执行这两个后处理动作，日志会明确说明已跳过。',
              ),
              _Bullet(
                '成功日志中可能出现 RECLAIM=ok：它表示 railgun 已恢复自身 cred、关闭 UHID 描述符并退出，KSU 继续提供 root。如果日志出现 PARKING，请勿 kill 该进程；重启可清除它。',
              ),
              _Paragraph(
                '注意：内置引擎是传参版，按运行内核的完整 uname -r 选择 profiles/<release>.txt 与 maps/<release>.map。当前随包 12.8、12.9、13.2 三套：12.8 为基线，12.9 已真机验证，13.2 仍是离线适配。更换其他内核 build 后需按 docs/ADAPTING.md 补 profile 与 map；运行时可把新文件放到 /data/local/tmp/ek99235/profiles 与 maps（清理开关开启时成功后会被删除），要随应用分发则需重新打包。',
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _ManualSection(
            icon: Icons.fact_check_rounded,
            title: '3. 越狱成功判定条件',
            children: [
              _Paragraph(
                '应用会逐项执行以下检查并输出日志；只有五项全部满足才判定为成功：',
              ),
              _Bullet('1. /proc/modules 中出现 kernelsu。对应日志：[INFO] Checking /proc/modules for kernelsu...'),
              _Bullet('2. /system/bin/su -c id 输出同时包含 uid=0(root) 与 context=u:r:ksu:s0。对应日志：[INFO] Running /system/bin/su -c id...'),
              _Bullet('3. getenforce 的输出为 Enforcing。对应日志：[INFO] Running getenforce...'),
              _Bullet('4. ksud debug info 的输出包含 lkm: true 与 runtime_mode: late-load。对应日志：[INFO] Running ksud debug info...'),
              _Bullet('5. 引擎的 DONE 标记为 ok。对应日志：[INFO] Checking DONE=ok...'),
              _Paragraph(
                '任意一项不满足都会判定失败并在日志中记录原因。su 的实际输出可能还包含 gid、groups 等字段，因此应用检查的是 uid=0(root) 和 context=u:r:ksu:s0 两个关键片段。',
              ),
              _Paragraph(
                '如果设备已经处于 kernelsu 已加载状态，应用会跳过漏洞链，只执行上述验证；此时若临时目录已被清理，会使用本应用上一次成功验证的 DONE 缓存，并在日志中明确标注。',
              ),
              _CodeBlock(
                '期望示例：\n'
                '[INFO] Checking /proc/modules for kernelsu...\n'
                '[OK] /proc/modules 中找到 kernelsu\n'
                '[INFO] Running /system/bin/su -c id...\n'
                '[INFO] Running getenforce...\n'
                '[INFO] Running ksud debug info...\n'
                '[INFO] Checking DONE=ok...\n'
                '[SUCCESS] 越狱成功',
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _ManualSection(
            icon: Icons.tune_rounded,
            title: '4. 拓展功能说明',
            children: [
              _Paragraph(
                '拓展功能页通过首页“拓展功能”进入，包含两个可持久化开关：',
              ),
              _Bullet(
                '越狱后清理临时目录：默认开启。判定成功后执行 rm -rf /data/local/tmp/ek99235，删除本次部署的运行文件；清理结果会写入实时日志。',
              ),
              _Bullet(
                '越狱后自动打开管理器：默认开启。判定成功后通过 shell 执行 monkey -p <目标管理器包名> 1 启动当前 ROOT 管理器；目标包名来自首页“ROOT管理器”行的选择或自动识别（如 SukiSU Nova 对应 com.sukisu.nova）。启动结果会写入实时日志。',
              ),
              _Bullet(
                '点击整行或右侧开关都可以切换；状态会持久化保存。两个动作都只在越狱判定成功后执行；失败时日志会明确记录已跳过。',
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _ManualSection(
            icon: Icons.article_rounded,
            title: '5. 实时日志与历史日志',
            children: [
              _Paragraph(
                '实时日志页：标题为“日志”，初始显示“暂无日志”；开始越狱后以等宽字体显示终端风格日志，新日志会自动滚动到底部；右上角“清空”按钮可清除当前日志。日志级别包括 [INFO]、[OK]、[ERROR]、[SUCCESS]、[ENGINE]（railgun 引擎输出）与 [CHAIN]（chain.sh 输出）。',
              ),
              _Paragraph(
                '历史日志页：标题为“历史”。每条记录包含：ROOT 管理器名称（粗体）、漏洞编号 CVE-2026-99235、时间戳、设备型号蓝色胶囊、内核版本浅蓝胶囊，以及右侧的成功/失败状态与耗时（例如“失败 106.4s”）。点击卡片可查看详情，包括五项判定结果和当次完整运行日志。',
              ),
              _Bullet(
                '成功记录：状态为“成功”，耗时为从点击一键越狱到全部检查与后处理结束的时间。',
              ),
              _Bullet(
                '失败记录：状态为“失败”，并保留失败原因与日志，便于排查；失败时不会执行成功后的清理与自动打开动作。',
              ),
              _Bullet(
                '历史记录保存在应用本地，最多保留最近 30 条；卸载应用或清除应用数据会清除历史与开关设置。',
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _ManualSection(
            icon: Icons.memory_rounded,
            title: '6. 设备信息自动检测',
            children: [
              _Paragraph(
                '首页“设备信息”卡片的字段全部在运行时自动检测，不使用固定文案：',
              ),
              _Bullet('内核版本：从系统属性 os.version 读取，失败时回退到 /proc/version 解析，最后尝试 uname -r。'),
              _Bullet('设备型号：读取 Build.MODEL。'),
              _Bullet('系统指纹：读取 Build.FINGERPRINT。'),
              _Bullet('SELinux 状态：读取 /sys/fs/selinux/enforce；失败时使用 getenforce，必要时回退到 ro.boot.selinux，并映射为“强制执行 (Enforcing)”“宽容模式 (Permissive)”或“已禁用 (Disabled)”。'),
              _Bullet('漏洞利用方式：固定显示 CVE-2026-99235。'),
              _Paragraph(
                '初始化时异步检测，字段显示“检测中...”；检测成功后显示真实值；失败显示“未获取到”。下拉首页可重新检测 Shizuku、设备信息与管理器列表。',
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _ManualSection(
            icon: Icons.help_center_rounded,
            title: '7. 异常处理与常见问题',
            children: [
              _Paragraph('Shizuku 未授权：', bold: true),
              _Bullet('先确认 Shizuku 已安装并正在运行；点击首页卡片请求权限。若权限被永久拒绝，请在 Shizuku 应用中重新允许 Railgun，或重启 Shizuku 后再试。'),
              _Paragraph('一键越狱提示 Shizuku 后端不匹配：', bold: true),
              _Bullet('使用无线调试或 ADB 启动 Shizuku，使其以 UID 2000（shell）运行；root 后端 UID 0 无法满足本利用链的 shell 起点。'),
              _Paragraph('su 命令不可用或输出不符：', bold: true),
              _Bullet('确认链已成功加载 kernelsu，并确认管理器已安装。可先重启到干净状态，再点击一键越狱。不要把 SELinux 手动切到 permissive 来绕过检查：成功判定要求 getenforce 输出 Enforcing。'),
              _Paragraph('ksud debug info 缺少 lkm/runtime_mode：', bold: true),
              _Bullet('可能模块不是 late-load 加载，或 ksud 版本不匹配。重启后重新执行，并检查 chain.log 中 ksud late-load 的结果。'),
              _Paragraph('auto slide failed / slot not verified / Cannot parse kallsyms：', bold: true),
              _Bullet('这些是引擎侧失败：分别表示 KASLR 泄漏失败、kmalloc-2k 重占未命中或 kallsyms 解析失败。重启到干净状态后再试；不要在同一已污染的启动上重复执行。'),
              _Paragraph('日志出现 PARKING：', bold: true),
              _Bullet('表示 railgun 未能安全完成自动回收，仍持有伪造 cred。不要 kill 它；重启即可清除。成功时通常会看到 RECLAIM=ok。'),
              _Paragraph('设备重启、卡死或检测失败：', bold: true),
              _Bullet('利用链可能触发内核 panic 或竞态失败。重启后先下拉刷新确认 Shizuku、设备信息与 SELinux 状态，再重新尝试。连续失败时检查内核 build 是否在随包支持的 12.8 / 12.9 / 13.2 列表中，或 profiles/<release>.txt 与 maps/<release>.map 是否存在。'),
              _Paragraph('内核或系统更新后失效：', bold: true),
              _Bullet('内置引擎为传参版：按 uname -r 自动选择 profiles/<release>.txt 与 maps/<release>.map。系统更新后若 release 不在随包列表，需要按 docs/ADAPTING.md 补 profile 与 map；不要在不匹配的内核上强行运行。'),
            ],
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text(
              'Railgun · com.railgun',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ManualSection extends StatelessWidget {
  const _ManualSection({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: AppColors.cream,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: AppColors.chestnut, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.chestnutDark,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.text, {this.bold = false});

  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 13,
          height: 1.55,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 5,
            height: 5,
            margin: const EdgeInsets.only(top: 8, right: 9),
            decoration: const BoxDecoration(
              color: AppColors.electricBlue,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                height: 1.55,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.creamBorder),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.chestnutDark,
          fontFamily: 'monospace',
          fontSize: 11.5,
          height: 1.5,
        ),
      ),
    );
  }
}
