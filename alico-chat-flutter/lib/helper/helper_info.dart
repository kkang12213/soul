import 'dart:io';

import 'package:android_id/android_id.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

class HelperInfo {
  static Future<String> getDeviceUnique() async {
    String identifierForVendor = "";
    if (Platform.isAndroid) {
      identifierForVendor = await const AndroidId().getId() ?? '';
    }
    if (Platform.isIOS) {
      DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
      var iosDeviceInfo = await deviceInfo.iosInfo;
      identifierForVendor = iosDeviceInfo.identifierForVendor ?? "";
    }
    return identifierForVendor;
  }

  static Future<PackageInfo> getPackageInfo() async {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();
    return packageInfo;
  }

  static Future<String> getModel() async {
    String model = "";
    if (Platform.isAndroid) {
      DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
      var androidDeviceInfo = await deviceInfo.androidInfo;
      model = androidDeviceInfo.model;
    }
    if (Platform.isIOS) {
      DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
      var iosDeviceInfo = await deviceInfo.iosInfo;
      model = iosDeviceInfo.model;
    }
    return model;
  }
}
