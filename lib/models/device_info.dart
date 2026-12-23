class DeviceInfo {
  final bool loading;
  final String? kernelVersion;
  final String? deviceModel;
  final String? systemFingerprint;
  final String? selinuxStatus;

  const DeviceInfo({
    required this.loading,
    this.kernelVersion,
    this.deviceModel,
    this.systemFingerprint,
    this.selinuxStatus,
  });

  factory DeviceInfo.loadingState() => const DeviceInfo(loading: true);

  factory DeviceInfo.loaded({
    String? kernelVersion,
    String? deviceModel,
    String? systemFingerprint,
    String? selinuxStatus,
  }) =>
      DeviceInfo(
        loading: false,
        kernelVersion: kernelVersion,
        deviceModel: deviceModel,
        systemFingerprint: systemFingerprint,
        selinuxStatus: selinuxStatus,
      );

  String show(String? value) {
    if (loading) return '检测中...';
    final v = value?.trim();
    if (v == null || v.isEmpty) return '未获取到';
    return v;
  }
}
