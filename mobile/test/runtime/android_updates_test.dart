import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoSwitch;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:new_bot_mobile/app.dart';
import 'package:new_bot_mobile/devices/bot_list.dart';
import 'package:new_bot_mobile/runtime/android_updates.dart';
import 'package:new_bot_mobile/runtime/phone_runtime.dart';
import 'package:new_bot_mobile/runtime/phone_scope.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';

import 'test_service.dart';

const header = {'schema': 1, 'channel': 'android-direct'};
const paused = {...header, 'available': false};
const latest = {
  ...header,
  'available': true,
  'versionName': '0.1.0',
  'versionCode': 29,
  'minSdk': 26,
  'abi': 'arm64-v8a',
  'bytes': 24800000,
  'notes': {'zh-Hans': '改善断线后的重连体验', 'en': 'Improved reconnection.'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('newbot/phone');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late PhoneStore store;
  late TestClient client;
  late AndroidUpdates updates;
  late Object build;
  final openings = <MethodCall>[];
  setUp(() {
    store = PhoneStore.open(':memory:');
    client = installTestClient()
      ..response = TestResponse(200, jsonEncode(latest));
    updates = AndroidUpdates(store);
    openings.clear();
    build = {'versionCode': 28, 'sdk': 34, 'arm64': true};
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'version':
          return '1.0.0 (28)';
        case 'androidBuild':
          return build;
        case 'openAndroidDownload':
          openings.add(call);
          return null;
        default:
          fail('Unexpected phone method ${call.method}');
      }
    });
  });
  tearDown(() {
    updates.dispose();
    store.close();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'Checks only the fixed endpoint without credentials or identifiers',
    () async {
      await updates.check();
      final request = client.requests.single;
      expect(
        request.uri.toString(),
        'https://www.newbot.app/m/android/v1/latest.json',
      );
      expect(request.method, 'GET');
      expect(request.body, isEmpty);
      expect(request.headers.values, isEmpty);
      expect(client.userAgent, isNull);
      expect(request.followRedirects, isFalse);
      expect(updates.result, isA<AndroidRelease>());
      expect(openings, isEmpty);
    },
  );

  test('Only a greater build number for the device can be installed', () async {
    for (final (version, sdk, arm64, result) in [
      (29, 34, true, UpdateStatus.current),
      (30, 34, true, UpdateStatus.older),
      (28, 25, true, UpdateStatus.incompatible),
      (28, 34, false, UpdateStatus.incompatible),
    ]) {
      build = {'versionCode': version, 'sdk': sdk, 'arm64': arm64};
      await updates.check();
      expect(updates.result, result);
    }
    expect(openings, isEmpty);
  });

  test('A paused manifest revokes the previous download', () async {
    await updates.check();
    client.response = TestResponse(200, jsonEncode(paused));
    await updates.check();
    expect(updates.result, UpdateStatus.paused);
  });

  test('The website can include its APK digest', () async {
    client.response = TestResponse(
      200,
      jsonEncode({...latest, 'sha256': 'ac' * 32}),
    );
    await updates.check();
    expect(updates.result, isA<AndroidRelease>());
  });

  test(
    'Malformed, unsupported or oversized manifests never offer a download',
    () async {
      for (final patch in <Map<String, Object?>>[
        {'schema': 1.0},
        {'schema': 2},
        {'channel': 'ios'},
        {'available': 'true'},
        {'versionName': '1.0'},
        {'versionName': '1.0.0000000000'},
        {'versionName': '1.0.1-beta'},
        {'versionCode': 2100000001},
        {'versionCode': '29'},
        {'versionCode': 29.0},
        {'versionCode': 0},
        {'minSdk': -1},
        {'bytes': 0},
        {'abi': 'x86_64'},
        {'url': 'https://example.test/'},
        {'sha256': 'malformed'},
        {
          'notes': {'zh-Hans': '改善体验'},
        },
        {
          'notes': {'zh-Hans': '改善体验', 'en': ' '},
        },
        {
          'notes': {'zh-Hans': '改善体验', 'en': 'x' * 1001},
        },
        {
          'notes': {'zh-Hans': '改善体验', 'en': 'a\u202eb'},
        },
      ]) {
        client.response = TestResponse(200, jsonEncode({...latest, ...patch}));
        await updates.check();
        expect(updates.result, UpdateStatus.invalid, reason: patch.toString());
      }
      client.response = TestResponse.stream(
        () => Stream.fromIterable([' ' * 16384, jsonEncode(latest)]),
      );
      await updates.check();
      expect(updates.result, UpdateStatus.invalid);
    },
  );

  test('A bad native build cannot trigger a download check', () async {
    build = {'versionCode': '28', 'sdk': 34, 'arm64': true};
    await updates.check();
    expect(updates.result, UpdateStatus.unavailable);
    expect(client.requests, isEmpty);
  });

  test(
    'Manual checks distinguish redirects, offline, timeout and invalid data',
    () async {
      for (final (response, status) in [
        (TestResponse(302, jsonEncode(latest)), UpdateStatus.unavailable),
        (
          TestResponse.stream(
            () => Stream.error(const SocketException('offline')),
          ),
          UpdateStatus.offline,
        ),
        (
          TestResponse.stream(() => Stream.error(TimeoutException('slow'))),
          UpdateStatus.timeout,
        ),
        (TestResponse(200, 'not JSON'), UpdateStatus.invalid),
      ]) {
        client.response = response;
        await updates.check();
        expect(updates.result, status);
      }
      expect(client.requests, hasLength(4));
    },
  );

  test('A failed automatic check stays quiet and consumes the daily attempt across restarts', () async {
    await updates.resume();
    expect(client.requests, isEmpty);
    store.setOption('updates/automatic', 'on');
    client.response = TestResponse(503, '');
    await Future.wait([updates.resume(), updates.resume()]);
    expect(updates.result, isNull);
    updates.dispose();
    updates = AndroidUpdates(store);
    await updates.resume();
    expect(client.requests, hasLength(1));
    await updates.check();
    expect(client.requests, hasLength(2));
    expect(updates.result, UpdateStatus.unavailable);
    store.setOption('updates/attempt', '0');
    await updates.resume();
    expect(client.requests, hasLength(3));
  });

  test(
    'A recent update survives a restart but disappears after installation',
    () async {
      store.setOption('updates/automatic', 'on');
      await updates.resume();
      updates.dispose();
      updates = AndroidUpdates(store);
      await updates.resume();
      expect(updates.result, isA<AndroidRelease>());
      build = {'versionCode': 29, 'sdk': 34, 'arm64': true};
      updates.dispose();
      updates = AndroidUpdates(store);
      await updates.resume();
      expect(updates.result, isNot(isA<AndroidRelease>()));
      expect(client.requests, hasLength(1));
    },
  );

  Future<void> settings(WidgetTester tester, TargetPlatform platform) async {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final local = PhoneRuntime(store);
    addTearDown(local.dispose);
    await tester.pumpWidget(
      PhoneScope(
        runtime: local,
        child: NewBot(language: store.language, home: const BotList()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(store.language == 'zh' ? '设置' : 'Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(store.language == 'zh' ? '更新记录' : 'What’s new'));
    await tester.pumpAndSettle();
  }

  testWidgets('iOS keeps local release notes with no Android checks', (
    tester,
  ) async {
    await settings(tester, TargetPlatform.iOS);
    expect(find.text('Check for updates'), findsNothing);
    expect(client.requests, isEmpty);
  });

  testWidgets(
    'Android shows localized release notes and opens the download page only on request',
    (tester) async {
      store.language = 'zh';
      await settings(tester, TargetPlatform.android);
      expect(client.requests, isEmpty);
      await tester.tap(find.text('检查更新'));
      await tester.pumpAndSettle();
      expect(find.textContaining('0.1.0 (29)'), findsOneWidget);
      expect(find.text('改善断线后的重连体验'), findsOneWidget);
      expect(openings, isEmpty);
      final download = find.text('前往下载页');
      await tester.ensureVisible(download);
      await tester.pumpAndSettle();
      await tester.tap(download);
      await tester.pumpAndSettle();
      expect(openings.single.arguments, isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('有新版本'), findsOneWidget);
    },
  );

  testWidgets('The automatic switch requests an update only after opt-in', (
    tester,
  ) async {
    await settings(tester, TargetPlatform.android);
    expect(find.textContaining('www.newbot.app'), findsOneWidget);
    final toggle = find.byType(CupertinoSwitch);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    expect(client.requests, isEmpty);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Improved reconnection.'), findsOneWidget);
    expect(client.requests, hasLength(1));
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    store.setOption('updates/attempt', '0');
    await updates.resume();
    expect(client.requests, hasLength(1));
  });

  testWidgets('Manual checks show the service pause and allow a retry', (
    tester,
  ) async {
    client.response = TestResponse(200, jsonEncode(paused));
    await settings(tester, TargetPlatform.android);
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Android downloads are paused'), findsOneWidget);
    expect(find.text('Open download page'), findsNothing);
    client.response = TestResponse(200, jsonEncode(latest));
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(find.text('Improved reconnection.'), findsOneWidget);
  });
}
