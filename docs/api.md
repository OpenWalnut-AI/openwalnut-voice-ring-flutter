# OpenWalnut Voice Ring Flutter API

Follow the [feature guide](./features.md) for complete command and event flows.

Supports Android, iOS, macOS and Windows x64. See [desktop setup and Android Gradle compatibility](../docs/desktop.md).

Use one session per signed-in account. The host handles authentication, permissions, recording consent and cloud storage. Keep the entire platform payload under `sdk/` together.

## Integration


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

The snippet belongs inside an async function. Supply the UI callbacks and handle failures. See the command reference below for the operation list and event schema. Keys and values must be JSON compatible. Await each command before starting another. Call close before switching accounts. Do not log health data, audio paths or BLE traffic. The package protects the source at distribution time. It does not provide encrypted BLE transport or prevent observation on a device.
### Optional Android shortcut

The Flutter plugin registers the HID channel automatically. To route paired volume keys, forward events from the foreground Flutter activity. Pair the ring in the system first. Keep the fallback so unrelated keys work normally.

```kotlin
override fun dispatchKeyEvent(event: android.view.KeyEvent): Boolean {
    val plugin = flutterEngine?.plugins?.get(ai.walnut.owvr.OpenWalnutVoiceRingPlugin::class.java)
        as? ai.walnut.owvr.OpenWalnutVoiceRingPlugin
    return plugin?.handleKey(event) == true || super.dispatchKeyEvent(event)
}
```


## Calls and errors

Await `ring.call(operation, options)` (Future<Object?>). Use JSON-compatible Dart maps. Catch StateError for command failures and handle stream errors separately.

Wait for open before issuing commands. Serialize calls except for stopping active work. After connection loss check `state`, then reconnect or scan if no ID is saved. Never retry destructive actions automatically. Stop active streams and close the session before switching accounts.

## Integration examples

Call this function from an async UI action after opening a session. Keep one `events` subscription for the lifetime of the view model. Deliver device and measurement events into that view model. On desktop, apply the platform's Bluetooth configuration before using the same Dart commands.

```dart
import 'package:openwalnut_voice_ring/openwalnut_voice_ring.dart';

Future<List<Map<String, dynamic>>> syncFromSelection(
  OpenWalnutVoiceRing ring,
  String selectedId,
) async {
  final state = await ring.call('connect', {'id': selectedId});
  if (state is! Map || state['connected'] != true) {
    throw StateError('Could not connect to the selected ring.');
  }

  final result = await ring.call('syncHistory');
  if (result is! List) throw StateError('Expected a history array.');
  return result.map((row) => Map<String, dynamic>.from(row as Map)).toList();
}

Future<void> startOxygenCheck(OpenWalnutVoiceRing ring) async {
  await ring.call('measure', {'kind': 'spo2', 'seconds': 30});
}
```

Before starting an oxygen check, use `ring.events.listen` to handle `vitals` with `kind == 'spo2'`. Display `oxygen` only when a final event confirms completion and the percentage is valid. Release the subscription and await `ring.close()` when switching accounts. The [feature guide](./features.md) shows the discovery, sleep, touch and audio flows.

## Command reference

Use an empty object when no arguments are needed. Replace example IDs and dimensions with actual values. A State reply acknowledges the command. For asynchronous work, observe the corresponding events.

| Operation | Example options | Result | Behavior |
| --- | --- | --- | --- |
| `state` | `{}` | State | Read the current session snapshot. |
| `prepare` | `{"request":true}` | State | Check Bluetooth availability. Request permissions only after a user action. |
| `scan` | `{}` | State | Discover devices for up to 15 seconds. Collect found events. |
| `stopScan` | `{}` | State | End discovery early. |
| `connect` | `{"id":"device-id"}` | State | Use the exact ID from a found event. |
| `reconnect` | `{}` | State | Use savedId. Opening a session alone does not reconnect. |
| `disconnect` | `{}` | State | Close the connection and keep the selection. |
| `forget` | `{}` | State | Remove local selection and shortcuts. Audio files remain. |
| `refresh` | `{}` | State | Read battery, steps and firmware. |
| `syncTime` | `{}` | State | Set ring time from the phone. |
| `details` | `{}` | State | Read hardware, device name, charging state and interval. |
| `interval` | `{"seconds":300}` | State | Choose 0, 60, 300, 600, 1200 or 1800 seconds. |
| `rename` | `{"name":"My Ring"}` | State | Use 1–11 printable ASCII characters. |
| `clearSteps` | `{"confirm":true}` | State | Erase hardware step counters after confirmation. |
| `clearHistory` | `{"confirm":true}` | State | Erase device history after confirmation. |
| `factoryReset` | `{"confirm":true}` | State | Restore factory settings after confirmation. |
| `led` | `{"on":true}` | State | Turn the LED on or off. |
| `find` | `{}` | State | Flash the LED and request vibration when supported. |
| `measure` | `{"kind":"heartRate","seconds":30}` | State | Choose heartRate, spo2 or temperature. Default duration is 30 seconds. Subscribe to vitals. |
| `stopMeasurement` | `{}` | State | Cancel an active reading. |
| `sport` | `{"kind":"running"}` | State | Choose walking, running or swimming. Monitor state.sport. |
| `stopSport` | `{}` | State | End the workout. |
| `syncHistory` | `{}` | Sample[] | Fetch hardware samples and return merged recent history. |
| `history` | `{}` | Sample[] | Read cached samples. |
| `sleep` | `{"since":1735689600000}` | SleepPoint[] | Pass Unix milliseconds. Charging, disconnection or a busy ring may yield an empty list. |
| `startVoiceRecording` | `{"consent":true}` | State | Start only after recording consent. |
| `stopVoiceRecording` | `{}` | State | Finalize audio before querying clips. |
| `stopMicrophone` | `{}` | State | Recover if streaming persists after stop. |
| `clips` | `{}` | Clip[] | List recordings for this account. |
| `togglePlayback` | `{"id":"clip-id"}` | State | Use a string ID returned by clips. |
| `deleteClip` | `{"id":"clip-id"}` | State | Ask for confirmation before deleting a recording. |
| `startTouch` | `{}` | State | Subscribe to touch and contact updates. |
| `stopTouch` | `{}` | State | Stop monitoring before using hold shortcuts. |
| `startImu` | `{}` | State | Start orientation updates. |
| `stopImu` | `{}` | State | End orientation updates. |
| `recenter` | `{}` | State | Reset the reference direction. |
| `startPinch` | `{"action":"soundCue","sensitivity":"medium"}` | State | Actions include soundCue (host plays sound), voiceMemo (add consent true), ledBeacon and heartRate. Sensitivity is low, medium (default) or high. |
| `stopPinch` | `{"keepImu":false}` | State | Stop gesture detection. Set keepImu to true to retain motion updates. |
| `readHid` | `{}` | State | Read supported modes and masks before changing settings. |
| `setHid` | `{"gestures":false,"mode":1,"width":1080,"height":1920}` | State | Use display pixels. Touch mode 4 requires consent true. Android snapPlayback requires a supported snapMode. |
| `recoverRecording` | `{"consent":true,"width":1080,"height":1920}` | State | Read touch capabilities, restart, reconnect and enable hold-to-record. Use display pixels. |
| `resetHold` | `{"consent":true,"width":1080,"height":1920}` | State | Restart and reconnect the device to recover hold recording. Use display pixels. |
| `pairSnap` | `{}` | State | Android only. Request system pairing. |
| `snapSettings` | `{}` | State | Android only. Open system Bluetooth settings. |

## Response objects

- **State** includes connected, savedId, battery (0–100 percent, 101 charging, 102 charged), steps, firmware, recording, hasAudio, microphoneLive, voiceMessage, playing, touchRecordingReady, touchMonitoring, imu, pinchListening and led. Device values may be missing or null before refresh.
- **State.hid** exposes touchMode, gestureMode, touchMask and gestureMask. **State.details** includes name, hardware, interval and chargingState. **State.sport** includes kind, since, steps, calories, heartRate, averageHeartRate, removed and error.
- **Sample[]** contains up to 80 recent history entries, newest first. See the field and unit notes below.
- **SleepPoint** contains source, at (Unix milliseconds) and asleep. No overnight score is supplied.
- **Clip** contains id (string), path (private file), at (Unix milliseconds) and durationMs.

## Results and events

All event messages contain type and value. Do not print raw events in production.

- found carries id, name and rssi. scanStopped or scanError terminates discovery. The state event includes connection, battery, live recording, saved shortcuts, HID capabilities and sport status. Check connected before starting work.
- History fields include timestamp in Unix seconds, steps, heart_rate, oxygen, hrv, stress, temperature in hundredths of °C, sport_mode, sleep_mode and sleep_stage. Missing data can be null or absent. Sleep stages are awake, light, deep and rem. These are sampled states without an overnight score. Other event timestamps use Unix milliseconds.
- vitals includes progress, waveform when available, worn state, heartRate, oxygen, hrv, stress, temperature in hundredths of °C, completed and error. A write acknowledgement is not a completed measurement.
- levels carries normalized audio bars. Audio is decoded to 8 kHz mono 16-bit WAV with a one-minute cap. At least 240 payload bytes are needed. The host must display recording status. On interruption check voiceMessage and clips for a partial file. A stored shortcut can arm recording after reconnect. Disable it before withdrawing consent.
- touch codes 0–7 mean hold, single, double, triple, up, down, left and right. contact carries x, y and pressed or null when cleared. motion carries pitch, roll, yaw, magnitudeG and pinchCount. pinch carries kind (single or doublePinch), impulseG and at.
- HID modes 0–3 select short videos, camera, music and slides. Mode 4 selects touch audio or the air photo shortcut depending on gestures. 255 turns the selected category off. Respect the reported capability masks. The OS controls pairing and media key routing.

Account configuration and WAV files are stored in application-private storage. Account hashing separates filenames and does not encrypt files. Never send paths, biometric data or audio to analytics. Close the session before account changes. This distribution does not include any cloud credentials or upload service.

## Save and replay a voice memo

The demo asks for consent for each recording. The SDK finalizes received audio in private application storage when the host calls `stopVoiceRecording` or recording ends automatically. No separate save command is required. The one-minute limit still applies.

To reproduce the demo behavior in your host, snapshot the IDs from `clips` before starting. Wait for the stop reply or a transition from recording to idle. Compare the new clip list against the snapshot. Replay only a single newly saved ID with `togglePlayback` while the app is visible, the microphone is idle and playback has not already started. Deduplicate the stop reply and event. A second toggle would stop playback. The SDK can already play hold-triggered clips.

If the session disconnects, moves to the background or receives no usable audio, the demo skips automatic playback. Check `voiceMessage` and the local clip list before retrying. Avoid logging clip paths or audio.

If the recording light stays off and no audio arrives, use the recording recovery panel below the connection status. Recovery requires separate consent. It reads capabilities with `readHid` and uses `resetHold` to restart and reconnect the ring without erasing data, replacing the current touch mode with hold-to-record. Keep fingers off the touch surface until reconnection. Start a new recording manually to verify audio. If interrupted, check the connection and touch mode before retrying.

### Recover a silent microphone

Use the updated host adapter with a connected, idle ring. Ask for explicit permission to restart and replace the current touch mode. Use the actual screen dimensions in pixels. Do not start another operation or switch devices until the call returns. Recovery does not initiate a recording. Check the returned connection state, then verify a new recording separately.

```dart
await ring.call('recoverRecording', {'consent': true, 'width': 1080, 'height': 1920});
```
