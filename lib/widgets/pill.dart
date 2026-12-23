import 'package:material_ui/material_ui.dart';

class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.text,
    required this.backgroundColor,
    required this.foregroundColor,
    this.maxWidth,
  });

  final String text;
  final Color backgroundColor;
  final Color foregroundColor;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: foregroundColor,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
    );
    if (maxWidth == null) return child;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth!),
      child: child,
    );
  }
}
