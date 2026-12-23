import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:openwalnut_voice_ring/desktop_ble.dart';
import 'package:universal_ble/universal_ble.dart';

class _Radio extends UniversalBlePlatform {
  final discoveries = StreamController<BleDevice>.broadcast(sync: true);
  int stops = 0;
  @override
  Stream<BleDevice> get scanStream => discoveries.stream;
  @override
  Future<void> startScan({
    ScanFilter? scanFilter,
    PlatformConfig? platformConfig,
  }) async {
    discoveries.add(
      BleDevice(
        deviceId: 'sample',
        name: 'OpenWalnut Voice Ring',
        rssi: -60,
        connectable: true,
      ),
    );
  }

  @override
  Future<void> stopScan() async {
    stops++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('maps radio status to the portable session', () {
    expect(DesktopBle.status(AvailabilityState.poweredOn), 'ready');
    expect(DesktopBle.status(AvailabilityState.poweredOff), 'poweredOff');
    expect(DesktopBle.status(AvailabilityState.unauthorized), 'unauthorized');
    expect(DesktopBle.status(AvailabilityState.resetting), 'unknown');
  });
  test(
    'receives the first discovery and stops scanning on cancellation',
    () async {
      final radio = _Radio();
      UniversalBle.setInstance(radio);
      final adapter = DesktopBle();
      for (var n = 1; n <= 2; n++) {
        final row = await adapter
            .listen('scan', null)
            .first
            .timeout(const Duration(seconds: 3));
        expect(row, [
          'sample',
          'OpenWalnut Voice Ring',
          -60,
          'available',
          [],
          [],
        ]);
        expect(radio.stops, n);
      }
      await radio.discoveries.close();
    },
  );
}
