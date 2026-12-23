import 'package:flutter/services.dart';

class ManagerInfo {
  final String package;
  final String name;

  const ManagerInfo({required this.package, required this.name});
}

class ManagerService {
  static const MethodChannel _channel = MethodChannel('stellar/managers');

  Future<List<ManagerInfo>> getInstalledManagers() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('getInstalledManagers');
      if (raw is List) {
        final result = <ManagerInfo>[];
        for (final item in raw) {
          if (item is Map) {
            final pkg = item['package'] as String? ?? '';
            final name = item['name'] as String? ?? pkg;
            if (pkg.isNotEmpty) {
              result.add(ManagerInfo(package: pkg, name: name));
            }
          }
        }
        return result;
      }
    } catch (_) {
    }
    return const [];
  }
}
