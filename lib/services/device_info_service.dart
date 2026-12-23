import 'package:flutter/services.dart';
import '../models/device_info.dart';

class DeviceInfoService {
  static const MethodChannel _channel = MethodChannel('stellar/device_info');

  Future<String?> _get(String method) async {
    try {
      final value = await _channel.invokeMethod<String>(method);
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) return null;
      return trimmed;
    } catch (_) {
      return null;
    }
  }

  Future<DeviceInfo> getAll() async {
    final values = await Future.wait<String?>([
      _get('getKernelVersion'),
      _get('getDeviceModel'),
      _get('getSystemFingerprint'),
      _get('getSelinuxStatus'),
    ]);
    return DeviceInfo.loaded(
      kernelVersion: values[0],
      deviceModel: values[1],
      systemFingerprint: values[2],
      selinuxStatus: values[3],
    );
  }
}
