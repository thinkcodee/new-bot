import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:new_bot_mobile/runtime/phone_platform.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';

final class AndroidUpdates extends ChangeNotifier {
  AndroidUpdates(this._store);

  final PhoneStore _store;
  UpdateResult? _result;
  bool _closed = false;
  bool _restored = false;
  HttpClient? _client;

  UpdateResult? get result => _result;
  bool get hasUpdate => _result is AndroidRelease;
  bool get isAutomatic => _store.option('updates/automatic') == 'on';

  void setAutomatic(bool enabled) {
    _store.setOption('updates/automatic', enabled ? 'on' : 'off');
    notifyListeners();
    if (enabled) unawaited(resume());
  }

  Future<void> resume() async {
    if (_closed || _result == UpdateStatus.checking) return;
    try {
      if (!isAutomatic) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      final previous = int.tryParse(_store.option('updates/attempt') ?? '');
      if (previous != null && now - previous < Duration.millisecondsPerDay) {
        if (_restored) return;
        final saved = _store.option('updates/latest');
        if (saved != null && saved.isNotEmpty) {
          await _check(automatic: true, saved: saved);
        }
        return;
      }
      _store.setOption('updates/latest', '');
      _store.setOption('updates/attempt', now.toString());
      await _check(automatic: true);
    } on Exception {
      // Skip automatic requests when the local rate limit cannot be saved.
    }
  }

  Future<void> check() => _check(automatic: false);

  Future<void> _check({required bool automatic, String? saved}) async {
    if (_closed || _result == UpdateStatus.checking) return;
    _restored = true;
    _result = UpdateStatus.checking;
    notifyListeners();
    try {
      final build = await PhonePlatform.androidBuild();
      if (_closed || (automatic && !isAutomatic)) return;
      final source = saved ?? await _fetch();
      if (_closed) return;
      final next = _parse(source, build);
      if (saved == null && isAutomatic) {
        _store.setOption(
          'updates/latest',
          next is AndroidRelease ? source : '',
        );
      }
      _result = next;
    } on TimeoutException {
      _result = UpdateStatus.timeout;
    } on SocketException {
      _result = UpdateStatus.offline;
    } on FormatException {
      _result = UpdateStatus.invalid;
    } on Exception {
      _result = UpdateStatus.unavailable;
    } finally {
      if (!_closed) {
        if (automatic && _result is! AndroidRelease) _result = null;
        notifyListeners();
      }
    }
  }

  Future<String> _fetch() async {
    const timeout = Duration(seconds: 10);
    final client = _client = HttpClient()
      ..userAgent = null
      ..connectionTimeout = timeout;
    try {
      return await _read(client).timeout(timeout);
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  @override
  void dispose() {
    _closed = true;
    _client?.close(force: true);
    super.dispose();
  }
}

Future<String> _read(HttpClient client) async {
  final uri = Uri.https('www.newbot.app', '/m/android/v1/latest.json');
  final request = await client.openUrl('GET', uri);
  request.followRedirects = false;
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) throw HttpException('Unavailable');
  const limit = 16 * 1024;
  if (response.contentLength > limit) throw const FormatException();
  final bytes = <int>[];
  await for (final part in response) {
    if (bytes.length + part.length > limit) throw const FormatException();
    bytes.addAll(part);
  }
  return utf8.decode(bytes);
}

sealed class UpdateResult {}

enum UpdateStatus implements UpdateResult {
  checking,
  current,
  older,
  paused,
  incompatible,
  timeout,
  offline,
  unavailable,
  invalid,
}

final class AndroidRelease implements UpdateResult {
  AndroidRelease(this.version, this.chinese, this.english);
  final String version, chinese, english;
}

UpdateResult _parse(String source, AndroidBuild build) {
  final Object? manifest = jsonDecode(source);
  if (manifest is! Map<String, dynamic> ||
      manifest['schema'] is! int ||
      manifest['schema'] != 1 ||
      manifest['channel'] != 'android-direct') {
    throw const FormatException();
  }
  if (manifest['available'] == false && manifest.length == 3) {
    return UpdateStatus.paused;
  }
  if (manifest
      case {
        'available': true,
        'versionCode': int code,
        'versionName': String name,
        'minSdk': int sdk,
        'abi': 'arm64-v8a',
        'bytes': int bytes,
        'notes':
            {'zh-Hans': String chinese, 'en': String english} && final notes,
      }
      when _validFields(manifest) &&
          notes.length == 2 &&
          code > 0 &&
          code <= 2100000000 &&
          sdk > 0 &&
          bytes > 0 &&
          RegExp(r'^[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}$').hasMatch(name) &&
          _validNote(chinese) &&
          _validNote(english)) {
    if (!build.arm64 || sdk > build.sdk) return UpdateStatus.incompatible;
    if (code == build.versionCode) return UpdateStatus.current;
    if (code < build.versionCode) return UpdateStatus.older;
    return AndroidRelease('$name ($code)', chinese.trim(), english.trim());
  }
  throw const FormatException();
}

bool _validFields(Map<String, dynamic> manifest) {
  if (manifest.length == 9) return true;
  return manifest.length == 10 &&
      switch (manifest['sha256']) {
        String digest => RegExp(r'^[0-9a-f]{64}$').hasMatch(digest),
        _ => false,
      };
}

bool _validNote(String value) =>
    value.trim().isNotEmpty &&
    value.length <= 1000 &&
    !RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f\u202a-\u202e\u2066-\u2069]')
        .hasMatch(value);
