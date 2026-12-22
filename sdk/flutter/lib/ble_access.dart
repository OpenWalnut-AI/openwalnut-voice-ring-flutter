import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

abstract final class BleAccess {
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  static Future<({bool granted, bool openSettings})> permission({
    required bool request,
  }) async {
    if (!isSupported) return (granted: false, openSettings: false);
    final permissions = await _requiredPermissions();
    final statuses = request
        ? (await permissions.request()).values
        : await Future.wait(permissions.map((permission) => permission.status));
    return (
      granted: statuses.every((status) => status.isGranted),
      openSettings: statuses.any(
        (status) => status.isPermanentlyDenied || status.isRestricted,
      ),
    );
  }

  static Future<bool> get requiresLocationForScan async =>
      defaultTargetPlatform == TargetPlatform.android &&
      (await DeviceInfoPlugin().androidInfo).version.sdkInt < 31;

  static Future<List<Permission>> _requiredPermissions() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await requiresLocationForScan
          ? [Permission.locationWhenInUse]
          : [Permission.bluetoothScan, Permission.bluetoothConnect];
    }
    return [Permission.bluetooth];
  }
}
