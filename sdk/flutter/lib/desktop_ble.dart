import 'dart:async';
import 'dart:typed_data';
import 'package:universal_ble/universal_ble.dart';

typedef _Channel = ({
  String device,
  String service,
  BleCharacteristic characteristic,
});

/// Adapts desktop GATT events to a single protected session.
class DesktopBle {
  final _channels = <_Channel>[];
  Future<void>? _notifications;
  Future<void> _cleanup = Future.value();

  Future<List<bool>> permission(bool request) async {
    if (request && !await UniversalBle.hasPermissions()) {
      await UniversalBle.requestPermissions();
    }
    final allowed = await UniversalBle.hasPermissions();
    return [allowed, !allowed];
  }

  static String status(AvailabilityState state) => switch (state) {
    AvailabilityState.poweredOn => 'ready',
    AvailabilityState.resetting => 'unknown',
    _ => state.name,
  };

  // Install the listener before starting a scan or enabling notifications.
  Stream<dynamic> _watch(
    Stream<dynamic> events,
    Future<void> Function() start,
    Future<void> Function() stop,
  ) {
    late StreamController<dynamic> output;
    late StreamSubscription<dynamic> subscription;
    late Future<void> started;
    output = StreamController(
      onListen: () {
        subscription = events.listen(output.add, onError: output.addError);
        started = start();
        started.catchError((Object e) {
          if (!output.isClosed && output.hasListener) output.addError(e);
        });
      },
      onCancel: () async {
        await subscription.cancel();
        try {
          await started;
        } catch (_) {}
        try {
          await stop();
        } catch (_) {}
      },
    );
    return output.stream;
  }

  Stream<String> _status() async* {
    yield status(await UniversalBle.getBluetoothAvailabilityState());
    yield* UniversalBle.availabilityStream.map(status);
  }

  Stream<dynamic> listen(String kind, dynamic args) {
    switch (kind) {
      case 'status':
        return _status();
      case 'scan':
        return _watch(
          UniversalBle.scanStream.map(
            (d) => [
              d.deviceId,
              d.name ?? d.rawName ?? '',
              d.rssi ?? -127,
              switch (d.connectable) {
                true => 'available',
                false => 'unavailable',
                null => 'unknown',
              },
              d.services,
              if (d.manufacturerDataList.isEmpty)
                <int>[]
              else
                d.manufacturerDataList.first.toUint8List(),
            ],
          ),
          () => UniversalBle.startScan(),
          () => UniversalBle.stopScan(),
        );
      case 'connect':
        final id = args[0] as String;
        return _watch(
          UniversalBle.connectionStream(
            id,
          ).distinct().map((c) => c ? 'connected' : 'disconnected'),
          () async {
            await _cleanup;
            await UniversalBle.connect(
              id,
              timeout: Duration(milliseconds: args[2]),
            );
          },
          () =>
              _cleanup = UniversalBle.disconnect(id).catchError((Object _) {}),
        );
      case 'notify':
        final c = _channels[args as int];
        final uuid = c.characteristic.uuid;
        return _watch(
          UniversalBle.characteristicValueStream(
            c.device,
            uuid,
            serviceId: c.service,
          ),
          () => _notifications = UniversalBle.subscribeNotifications(
            c.device,
            c.service,
            uuid,
          ),
          () => UniversalBle.unsubscribe(c.device, c.service, uuid),
        );
      default:
        throw UnsupportedError(kind);
    }
  }

  Future<List> services(String device) async {
    final services = await UniversalBle.discoverServices(device);
    _channels.clear();
    _notifications = null;
    return [
      for (final s in services)
        [
          s.uuid,
          [
            for (final c in s.characteristics)
              _describe((device: device, service: s.uuid, characteristic: c)),
          ],
        ],
    ];
  }

  List _describe(_Channel channel) {
    final c = channel.characteristic;
    _channels.add(channel);
    return [
      c.uuid,
      c.properties.contains(CharacteristicProperty.write),
      c.properties.contains(CharacteristicProperty.writeWithoutResponse),
      c.properties.contains(CharacteristicProperty.notify),
      _channels.length - 1,
    ];
  }

  Future<void> write(List args) async {
    final c = _channels[args[0] as int];
    await _notifications;
    await UniversalBle.write(
      c.device,
      c.service,
      c.characteristic.uuid,
      Uint8List.fromList(List<int>.from(args[1])),
      withoutResponse: !(args[2] as bool),
    );
  }

  // The non-Android core consumes the payload capacity, not the full ATT MTU.
  Future<int> capacity(List args) async =>
      await UniversalBle.requestMtu(args[0], args[1]) - 3;
}
