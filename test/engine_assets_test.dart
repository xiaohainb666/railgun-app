import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kernel releases shipped with the parameterized engine.  The app deploys the
/// matching `profiles/<release>.txt` and `maps/<release>.map` next to railgun;
/// the engine selects them by the running `uname -r`.
const List<String> _supportedReleases = [
  '6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k',
  '6.12.81-android16-6-g84df9a467c3b-abogki592481371-4k',
  '6.12.81-android16-6-g4b700b5a3cba-abogki597212385-4k',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled profiles cover every supported kernel release', () async {
    for (final release in _supportedReleases) {
      final profile = await rootBundle
          .loadString('assets/engine/profiles/$release.txt');
      expect(profile, contains('release=$release'));
      final keys = profile
          .split('\n')
          .map((line) => line.split('#').first.trim())
          .where((line) => line.isNotEmpty && line.contains('='))
          .toList();
      // 84 numeric keys plus release/token metadata.
      expect(keys.length, greaterThanOrEqualTo(84));
    }
  });

  test('bundled maps and scripts are present', () async {
    for (final release in _supportedReleases) {
      final map = await rootBundle.load('assets/engine/maps/$release.map');
      expect(map.lengthInBytes, greaterThan(1 * 1024 * 1024));
    }

    final run = await rootBundle.loadString('assets/engine/run.sh');
    expect(run, contains('maps/\$RELEASE.map'));

    final chain = await rootBundle.loadString('assets/engine/chain.sh');
    expect(chain, contains('maps/\$RELEASE.map'));
    expect(chain, contains('ksud_from_manager.sh'));

    final check = await rootBundle.loadString('assets/engine/check_uhid.sh');
    expect(check, contains('maps/\$RELEASE.map'));
  });
}
