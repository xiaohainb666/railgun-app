import 'package:flutter/services.dart';
import '../models/shizuku_status.dart';

class ShizukuService {
  static const MethodChannel _channel = MethodChannel('stellar/shizuku');

  ShizukuService() {
    _channel.setMethodCallHandler(_onNativeCall);
  }

  void Function(ShizukuStatusInfo info)? onStatusChanged;

  Future<ShizukuStatusInfo> checkStatus() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('checkShizukuStatus');
      if (raw is Map) {
        return ShizukuStatusInfo.fromMap(Map<dynamic, dynamic>.from(raw));
      }
    } catch (_) {
      // Keep the card in its non-authorized visual state when the bridge is
      // temporarily unavailable (for example while Shizuku is restarting).
    }
    return ShizukuStatusInfo.unknown();
  }

  Future<bool> requestPermission() async {
    try {
      final result = await _channel.invokeMethod<bool>('requestShizukuPermission');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<dynamic> _onNativeCall(MethodCall call) async {
    if (call.method == 'statusChanged' && call.arguments is Map) {
      final info = ShizukuStatusInfo.fromMap(
        Map<dynamic, dynamic>.from(call.arguments as Map),
      );
      onStatusChanged?.call(info);
    }
    return null;
  }
}
