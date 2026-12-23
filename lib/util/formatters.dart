String _two(int value) => value.toString().padLeft(2, '0');

String formatDateTime(DateTime time) {
  return '${time.year}-${_two(time.month)}-${_two(time.day)} '
      '${_two(time.hour)}:${_two(time.minute)}:${_two(time.second)}';
}

String formatClock(DateTime time) {
  return '${_two(time.hour)}:${_two(time.minute)}:${_two(time.second)}';
}

String formatDuration(int milliseconds) {
  return '${(milliseconds / 1000).toStringAsFixed(1)}s';
}

String compactText(String input, {int max = 500}) {
  final text = input.trim();
  if (text.length <= max) return text;
  return '${text.substring(0, max)}…';
}
