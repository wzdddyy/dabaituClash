import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

const _deviceIdKey = 'dabai_tu_device_id';

String? daBaiTuDeviceId;
String? daBaiTuDevicePlatform;

Future<void> initDaBaiTuDevice() async {
  daBaiTuDevicePlatform = Platform.operatingSystem;
  try {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_deviceIdKey);
    if (id == null || id.isEmpty) {
      final random = Random.secure();
      id = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await prefs.setString(_deviceIdKey, id);
    }
    daBaiTuDeviceId = id;
  } catch (_) {
    daBaiTuDeviceId = null;
  }
}

Map<String, String> daBaiTuDeviceHeaders() {
  final id = daBaiTuDeviceId;
  if (id == null || id.isEmpty) return const {};
  final platform = daBaiTuDevicePlatform ?? Platform.operatingSystem;
  return {
    'X-Device-Id': id,
    'X-Device-Platform': platform,
    'X-Device-Name': 'DaBaiTu $platform',
  };
}
