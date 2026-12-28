import 'package:flutter/services.dart';
import 'package:new_bot_mobile/devices/alert_target.dart';
import 'package:new_bot_mobile/pairing/phone_transport.dart';
import 'package:new_bot_mobile/runtime/online.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';

class EraseFailed implements Exception {}

abstract final class PhonePlatform {
  static List<NativeTransport> get transports => [
    for (final slot in ['', '1', '2', '3']) NativeTransport(slot),
  ];

  static const _phone = MethodChannel('newbot/phone');

  static Future<PhoneStore> open() async {
    final path = await _phone.invokeMethod<Object>('database');
    if (path is! String || path.isEmpty) {
      throw const FormatException('Invalid phone database path');
    }
    final store = PhoneStore.open(path);
    try {
      if (store.erasePending) {
        await alertChannel.invokeMethod<void>('clear');
        for (final transport in transports) {
          await transport.remove();
        }
        await Online.vault.deleteAll();
        store.finishErase();
      }
      return store;
    } catch (_) {
      store.close();
      throw EraseFailed();
    }
  }

  static Future<String> version() async {
    final value = await _phone.invokeMethod<Object>('version');
    return value is String ? value : '';
  }
}
