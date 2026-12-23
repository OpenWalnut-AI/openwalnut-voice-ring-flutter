import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:path_provider/path_provider.dart';

import 'ble_access.dart';
import 'desktop_ble.dart';

class _Engine {
  final DynamicLibrary library = DynamicLibrary.open(switch (Platform
      .operatingSystem) {
    'android' => 'libowvrcore.so',
    'ios' => 'OpenWalnutVoiceRingCore.framework/OpenWalnutVoiceRingCore',
    'macos' =>
      '${File(Platform.resolvedExecutable).parent.parent.path}/Frameworks/VoiceRingCore.framework/VoiceRingCore',
    'windows' =>
      '${File(Platform.resolvedExecutable).parent.path}/owvrcore.dll',
    _ => throw UnsupportedError(Platform.operatingSystem),
  });
  late final _drop = library
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('owvr_drop');
  late final _step = library
      .lookupFunction<
        Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>),
        Pointer<Utf8> Function(Pointer<Void>, Pointer<Utf8>)
      >('owvr_step');
  late final Pointer<Void> _context = library
      .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
        'owvr_open',
      )();
  _Engine() {
    if (_context == nullptr)
      throw StateError('OpenWalnutVoiceRing initialization failed');
  }
  List pump(List? message) {
    final input = (message == null ? '' : jsonEncode(message)).toNativeUtf8();
    try {
      final result = _step(_context, input);
      if (result == nullptr)
        throw StateError('OpenWalnutVoiceRing runtime failed');
      return jsonDecode(result.toDartString()) as List;
    } finally {
      malloc.free(input);
    }
  }

  void dispose() => _drop(_context);
}

/// One foreground session per signed-in account.
class OpenWalnutVoiceRing with WidgetsBindingObserver {
  static bool _busy = false;
  static const _snap = MethodChannel('avo/owvr_snap');
  final _core = _Engine();
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final _pending = <int, Completer<Object?>>{};
  final _streams = <int, StreamSubscription<dynamic>>{};
  final _channels = <int, Characteristic>{};
  final _settings = <String, String>{};
  late final File _file;
  late final String _folder;
  final DesktopBle? _desktop = Platform.isMacOS || Platform.isWindows
      ? DesktopBle()
      : null;
  late final _ble = FlutterReactiveBle();
  AudioPlayer? _player;
  StreamSubscription<void>? _completed;
  Timer? _timer;
  int _serial = 0;
  bool _closed = false;
  Future<void>? _closing;
  OpenWalnutVoiceRing._();
  Stream<Map<String, dynamic>> get events => _events.stream;

  static Future<OpenWalnutVoiceRing> open(String account) async {
    if (_busy || account.trim().isEmpty)
      throw StateError('Use one nonempty account at a time');
    _busy = true;
    OpenWalnutVoiceRing? ring;
    try {
      ring = OpenWalnutVoiceRing._();
      await ring._start(account);
      return ring;
    } catch (_) {
      if (ring != null) await ring._dispose();
      _busy = false;
      rethrow;
    }
  }

  Future<void> _start(String owner) async {
    final root = (await getApplicationSupportDirectory()).path.replaceAll(
      '\\',
      '/',
    );
    final key = sha256.convert(utf8.encode(owner)).toString();
    await _migrateVoiceRingData(root, key);
    _folder = '$root/owvr_recordings/$key';
    _file = File('$root/owvr-$key.json');
    if (await _file.exists())
      _settings.addAll(
        Map<String, String>.from(jsonDecode(await _file.readAsString())),
      );
    final info = DeviceInfoPlugin();
    final phone = _desktop != null
        ? Platform.operatingSystem
        : Platform.isAndroid
        ? (await info.androidInfo).model
        : (await info.iosInfo).utsname.machine;
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid)
      _snap.setMethodCallHandler((m) async {
        _send(['snap', m.method, m.arguments]);
      });
    await _invoke('open', {
      'owner': owner,
      'key': key,
      'android': Platform.isAndroid,
      'phone': phone,
      'root': root,
      'values': _settings,
      'life': WidgetsBinding.instance.lifecycleState?.name ?? 'resumed',
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _send(['life', state.name]);

  bool _recovering = false;

  Future<Object?> call(
    String operation, [
    Map<String, Object?> options = const {},
  ]) async {
    if (_closed ||
        _closing != null ||
        operation == 'open' ||
        operation == 'close')
      throw StateError('Unavailable operation');
    if (operation == 'recoverRecording') {
      if (_recovering) throw StateError('Recovery pending');
      final args = Map<String, Object?>.of(options);
      if (args['consent'] != true) {
        throw ArgumentError('Recovery requires consent');
      }
      _recovering = true;
      try {
        await call('readHid');
        return await call('resetHold', args);
      } finally {
        _recovering = false;
      }
    }
    return _invoke(operation, options);
  }

  Future<Object?> _invoke(String op, Map options) {
    final c = Completer<Object?>();
    _pending[++_serial] = c;
    _send(['call', _serial, op, options]);
    return c.future;
  }

  void _send([List? message]) {
    if (_closed) return;
    try {
      final batch = _core.pump(message);
      _timer?.cancel();
      final delay = batch[0] as int;
      if (delay >= 0)
        _timer = Timer(Duration(milliseconds: delay), () => _send());
      for (final m in batch[1] as List) {
        switch (m[0]) {
          case 'result':
            final c = _pending.remove(m[1]);
            if (m[2] == null) {
              c?.complete(m[3]);
            } else {
              c?.completeError(StateError(m[2]));
            }
          case 'event':
            _events.add(Map<String, dynamic>.from(m[1]));
          case 'store':
            if (m[2] == null) {
              _settings.remove(m[1]);
            } else {
              _settings[m[1]] = m[2];
            }
            final temp = File('${_file.path}.tmp');
            temp.writeAsStringSync(jsonEncode(_settings), flush: true);
            temp.renameSync(_file.path);
          case 'listen':
            final id = m[1] as int;
            try {
              _streams[id] = _listen(m[2], m[3]).listen(
                (v) => _send(['data', id, v]),
                onError: (Object _) => _send(['error', id]),
                onDone: () => _send(['end', id]),
              );
            } catch (_) {
              scheduleMicrotask(() => _send(['error', id]));
            }
          case 'request':
            unawaited(_reply(m[1], m[2], m[3]));
        }
      }
    } catch (e) {
      _events.addError(e);
      unawaited(_dispose());
    }
  }

  Stream<dynamic> _listen(String kind, dynamic a) {
    if (_desktop case final desktop?) return desktop.listen(kind, a);
    switch (kind) {
      case 'status':
        return _ble.statusStream.map((v) => v.name);
      case 'scan':
        return _ble
            .scanForDevices(withServices: [], scanMode: ScanMode.lowLatency)
            .map(
              (d) => [
                d.id,
                d.name,
                d.rssi,
                d.connectable.name,
                d.serviceUuids.map((u) => u.toString()).toList(),
                d.manufacturerData,
              ],
            );
      case 'connect':
        final services = {
          for (final e in (a[1] as Map).entries)
            Uuid.parse(e.key): List<String>.from(
              e.value,
            ).map(Uuid.parse).toList(),
        };
        final timeout = Duration(milliseconds: a[2]);
        final updates = a[3] == null
            ? _ble.connectToDevice(
                id: a[0],
                servicesWithCharacteristicsToDiscover: services,
                connectionTimeout: timeout,
              )
            : _ble.connectToAdvertisingDevice(
                id: a[0],
                withServices: [],
                prescanDuration: Duration(milliseconds: a[3]),
                servicesWithCharacteristicsToDiscover: services,
                connectionTimeout: timeout,
              );
        return updates.map((v) => v.connectionState.name);
      case 'notify':
        return _channels[a]!.subscribe();
      default:
        throw UnsupportedError(kind);
    }
  }

  Future<void> _reply(int id, String op, dynamic a) async {
    try {
      final result = await _request(op, a);
      _send(['reply', id, null, result]);
    } catch (_) {
      _send(['reply', id, true, null]);
    }
  }

  List _describe(Characteristic c) {
    final index = _channels.length;
    _channels[index] = c;
    return [
      c.id.toString(),
      c.isWritableWithResponse,
      c.isWritableWithoutResponse,
      c.isNotifiable,
      index,
    ];
  }

  File _clip(String path) {
    final f = File(path);
    if (f.parent.absolute.path.replaceAll('\\', '/') !=
            Directory(_folder).absolute.path.replaceAll('\\', '/') ||
        !RegExp(r'^\d+\.wav(\.part)?$').hasMatch(f.uri.pathSegments.last))
      throw ArgumentError();
    return f;
  }

  Future<dynamic> _request(String op, dynamic a) async {
    switch (op) {
      case 'permission':
        if (_desktop case final desktop?) return desktop.permission(a);
        final p = await BleAccess.permission(request: a);
        return [p.granted, p.openSettings];
      case 'cancel':
        await _streams.remove(a)?.cancel();
      case 'services':
        if (_desktop case final desktop?) return desktop.services(a);
        final services = await _ble.getDiscoveredServices(a);
        _channels.clear();
        return [
          for (final s in services)
            [s.id.toString(), s.characteristics.map(_describe).toList()],
        ];
      case 'write':
        if (_desktop case final desktop?) return desktop.write(a);
        await _channels[a[0]]!.write(List<int>.from(a[1]), withResponse: a[2]);
      case 'mtu':
        if (_desktop case final desktop?) return desktop.capacity(a);
        return _ble.requestMtu(deviceId: a[0], mtu: a[1]);
      case 'snap':
        if (Platform.isAndroid) return _snap.invokeMethod(a[0], a[1]);
      case 'play':
        final player = _player ??= AudioPlayer();
        _completed ??= player.onPlayerComplete.listen((_) {
          if (player.state == PlayerState.completed) _send(['played']);
        });
        await player.play(
          DeviceFileSource(_clip(a).path, mimeType: 'audio/wav'),
          ctx: AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.speech,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.gainTransient,
            ),
          ),
        );
      case 'stop':
        await _player?.stop();
      case 'folder':
        return Directory(_folder).exists();
      case 'mkdir':
        await Directory(_folder).create(recursive: true);
      case 'list':
        final files = <List>[];
        await for (final f in Directory(_folder).list(followLinks: false)) {
          if (f is File && f.path.endsWith('.wav'))
            files.add([f.path.replaceAll('\\', '/'), await f.length()]);
        }
        return files;
      case 'exists':
        return _clip(a).exists();
      case 'delete':
        await _clip(a).delete();
      case 'save':
        await _clip(a[0]).writeAsBytes(base64Decode(a[1]), flush: true);
      case 'rename':
        await _clip(a[0]).rename(_clip(a[1]).path);
      default:
        throw UnsupportedError(op);
    }
    return null;
  }

  Future<void> close() => _closing ??= _finish();
  Future<void> _finish() async {
    if (_closed) return;
    try {
      await _invoke('close', {}).timeout(const Duration(seconds: 12));
    } finally {
      await _dispose();
    }
  }

  Future<void> _dispose() async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isAndroid) _snap.setMethodCallHandler(null);
    for (final c in _pending.values) {
      c.completeError(StateError('Session closed'));
    }
    _pending.clear();
    _core.dispose();
    unawaited(_events.close());
    try {
      await Future.wait([
        for (final s in _streams.values) s.cancel(),
        if (_completed != null) _completed!.cancel(),
        if (_player != null) _player!.dispose(),
      ]);
    } finally {
      _busy = false;
    }
  }
}

// Preserve account settings and audio when upgrading from the factory-branded SDK.
Future<void> _migrateVoiceRingData(String root, String key) async {
  final old = String.fromCharCodes([105, 122, 49, 54]);
  final previous = File('$root/$old-$key.json');
  final current = File('$root/owvr-$key.json');
  if (!await current.exists() && await previous.exists()) {
    final data = jsonDecode(await previous.readAsString()) as Map;
    final migrated = <String, dynamic>{};
    for (final entry in data.entries) {
      final field = (entry.key as String)
          .replaceFirst(RegExp('^${old}_ring'), 'openwalnut_voice_ring')
          .replaceFirst(RegExp('^${old}_'), 'owvr_');
      migrated[field] = entry.value;
    }
    final temp = File('${current.path}.tmp');
    await temp.writeAsString(jsonEncode(migrated), flush: true);
    await temp.rename(current.path);
  }
  final recordings = Directory('$root/${old}_recordings/$key');
  final target = Directory('$root/owvr_recordings/$key');
  if (!await target.exists() && await recordings.exists()) {
    await target.parent.create(recursive: true);
    await recordings.rename(target.path);
  }
}
