import 'package:flutter/services.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';

abstract final class PhonePlatform {
  static const _phone = MethodChannel('newbot/phone');

  static Future<PhoneStore> open() async {
    final path = await _phone.invokeMethod<Object>('database');
    if (path is! String || path.isEmpty) {
      throw const FormatException('Invalid phone database path');
    }
    return PhoneStore.open(path);
  }

  static Future<String> version() async {
    final value = await _phone.invokeMethod<Object>('version');
    return value is String ? value : '';
  }
}
