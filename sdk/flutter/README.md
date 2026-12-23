# OpenWalnut Voice Ring Protected for Flutter 0.2.1

Supports Android, iOS, macOS and Windows x64. See [desktop setup and Android Gradle compatibility](../../docs/desktop.md).

The package exposes the JSON-compatible command interface. The original typed source client and raw packet API are private. Native libraries contain the compiled protocol and a bundled QuickJS interpreter. They run local bytecode only. Keep the QuickJS license with the SDK. No WebView or extra Flutter engine is required.

1. Copy this entire folder into packages/openwalnut_voice_ring in the host. Add the dependency below. Use Flutter 3.38.4 and Dart 3.10 or a compatible toolchain. Run flutter pub get and rebuild the app.
2. Android requires Java 17, compile SDK 36 and minimum SDK 24. Supported ABIs are arm64-v8a, armeabi-v7a and x86_64. Use the app build target. Grant nearby device permissions on Android 12+ or location on older phones.
3. iOS requires CocoaPods, iOS 15 or newer and an arm64 device or Apple Silicon simulator. Set NSBluetoothAlwaysUsageDescription and PERMISSION_BLUETOOTH=1 for permission_handler_apple in the Podfile. Keep the embedded OpenWalnutVoiceRingCore framework. For iOS 27 SDK builds use a host with UIScene support.
4. Do not also install the original openwalnut_voice_ring plugin or the add-to-app runtime. Open one session per account and subscribe before scanning. Provide your own UI for permissions and recording consent.

```yaml
dependencies:
  openwalnut_voice_ring:
    path: packages/openwalnut_voice_ring
```

```dart
import 'package:openwalnut_voice_ring/openwalnut_voice_ring.dart';

final ring = await OpenWalnutVoiceRing.open(accountId);
final subscription = ring.events.listen(handleEvent, onError: handleFailure);
try {
  await ring.call('prepare', {'request': true});
  await ring.call('scan');
  // Implement selectRing using the found events received by handleEvent.
  final id = await selectRing();
  await ring.call('connect', {'id': id});
  final samples = await ring.call('syncHistory') as List;
  // Invoke recording only in response to the user's explicit action.
  if (await askForRecordingConsent()) {
    await ring.call('startVoiceRecording', {'consent': true});
    await waitForStopAction();
    await ring.call('stopVoiceRecording');
    final clips = await ring.call('clips') as List;
  }
} finally {
  await subscription.cancel();
  await ring.close();
}
```

The snippet belongs inside an async function. Supply the UI callbacks and handle failures. See [the API reference](../../docs/api.md) for the operation list and event schema. Keys and values must be JSON compatible. Await each command before starting another. Call close before switching accounts. Do not log health data, audio paths or BLE traffic. The package protects the source at distribution time. It does not provide encrypted BLE transport or prevent observation on a device.
### Optional Android shortcut

The Flutter plugin registers the HID channel automatically. To route paired volume keys, forward events from the foreground Flutter activity. Pair the ring in the system first. Keep the fallback so unrelated keys work normally.

```kotlin
override fun dispatchKeyEvent(event: android.view.KeyEvent): Boolean {
    val plugin = flutterEngine?.plugins?.get(ai.walnut.owvr.OpenWalnutVoiceRingPlugin::class.java)
        as? ai.walnut.owvr.OpenWalnutVoiceRingPlugin
    return plugin?.handleKey(event) == true || super.dispatchKeyEvent(event)
}
```

