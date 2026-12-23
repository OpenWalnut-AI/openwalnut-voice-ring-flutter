# Flutter desktop integration

Use Flutter 3.38.4 and the same local package and [command API](api.md) on all four platforms. Desktop uses the operating system Bluetooth stack via universal_ble. Only one session should own the scanner. Release other phone connections before testing.

## macOS

Target macOS 12+ (Apple Silicon or Intel). Install CocoaPods. Add NSBluetoothAlwaysUsageDescription to Runner/Info.plist. Grant com.apple.security.device.bluetooth in both sandbox entitlements. The supplied Podfile raises older pod deployment targets for current Xcode. Keep VoiceRingCore.framework embedded and signed. The signed application bundle loads it from Contents/Frameworks.

## Windows

Build x64 on Windows 10 2004 or newer with Visual Studio 2022 Desktop development with C++, CMake 3.21+, NuGet and the Windows SDK. Allow Bluetooth in system settings. For packaged apps add the bluetooth device capability. Ship the entire Release folder including owvrcore.dll and all Flutter dependencies. ARM64 native binaries are not included.

## Run the demo

From demos/flutter run flutter pub get and then flutter run -d macos or flutter run -d windows. For an offline session check use flutter run -d macos -t lib/smoke.dart or the equivalent Windows target. The check exits after opening, reading state and listing clips. No BLE permission is requested.

Select Scan, choose a device, then run checks and export the status-only JSON report. The app displays the path. Manually check history sync, measurement completion, touch events, recording with consent, save and playback. Disconnect and use Reconnect. The demo defaults to English and can switch to Chinese. Mobile uses its existing WebView. Desktop uses Flutter widgets. OS-level keyboard shortcuts and Android snap pairing are outside the desktop API.

## Android host compatibility

Flutter also registers universal_ble on Android. For Android Gradle Plugin 8, add this block to the root android/build.gradle.kts as in the demo. Keep the existing Kotlin Android plugin declaration in settings.gradle.kts.

```kotlin
subprojects {
    if (name == "universal_ble") {
        pluginManager.withPlugin("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
}
```

## Validation

On macOS use `./scripts/build.sh flutter-macos` at the repository root. The Xcode targets include a compatibility script to verify each Flutter framework architecture individually with Xcode 27. Run `./scripts/build.sh test` for the simulated command suite, browser export checks and Dart desktop tests. On Windows run `flutter build windows --release` from demos/flutter. The Windows workflow builds the packaged offline check first and then builds the interactive app. Neither step establishes a physical BLE connection.
