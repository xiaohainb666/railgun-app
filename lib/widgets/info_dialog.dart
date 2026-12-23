import 'package:material_ui/material_ui.dart';

Future<void> showInfoDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '知道了',
  String? cancelLabel,
  Future<void> Function()? onConfirm,
}) async {
  if (!context.mounted) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          if (cancelLabel != null)
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                cancelLabel,
                style: const TextStyle(color: Color(0xFF6B7280)),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  if (confirmed == true && onConfirm != null) {
    await onConfirm();
  }
}

void showAppSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
