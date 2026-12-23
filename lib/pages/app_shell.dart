import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../widgets/railgun_backdrop.dart';
import 'history_page.dart';
import 'home_page.dart';
import 'log_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.app});

  final AppState app;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _index = 0;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      HomePage(app: widget.app),
      LogPage(app: widget.app),
      HistoryPage(app: widget.app),
    ];
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.app.initialize();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.app.refreshShizuku();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: AppColors.pageBackground,
      body: Stack(
        children: [
          const Positioned.fill(child: RailgunBackdrop()),
          IndexedStack(
            index: _index,
            children: _pages,
          ),
        ],
      ),
      bottomNavigationBar: _FloatingNav(
        index: _index,
        onChanged: (value) => setState(() => _index = value),
      ),
    );
  }
}

class _FloatingNav extends StatelessWidget {
  const _FloatingNav({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const _labels = ['首页', '日志', '历史'];
  static const _icons = [
    Icons.home_rounded,
    Icons.terminal_rounded,
    Icons.history_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          height: 66,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: AppColors.divider.withValues(alpha: 0.8),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.electricBlue.withValues(alpha: 0.18),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: List.generate(_labels.length, (i) {
              final selected = index == i;
              final color =
                  selected ? AppColors.electricBlue : AppColors.textSecondary;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: selected,
                  label: _labels[i],
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => onChanged(i),
                    splashColor: AppColors.electricBlue.withValues(alpha: 0.08),
                    highlightColor:
                        AppColors.electricBlue.withValues(alpha: 0.04),
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOut,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.electricBlue.withValues(alpha: 0.10)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_icons[i], size: 22, color: color),
                            const SizedBox(height: 2),
                            Text(
                              _labels[i],
                              style: TextStyle(
                                color: color,
                                fontSize: 11.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
