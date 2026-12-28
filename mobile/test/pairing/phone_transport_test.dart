import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:new_bot_mobile/pairing/phone_transport.dart';
import 'package:new_bot_mobile/pairing/protocol.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('newbot/pairing');
  const connection = EventChannel('newbot/connection');
  final transport = NativeTransport();
  final pin = base64Url.encode(List.filled(32, 1)).replaceAll('=', '');
  final token = base64Url.encode(List.filled(32, 2)).replaceAll('=', '');
  final nonce = base64Url.encode(List.filled(16, 3)).replaceAll('=', '');
  final invite = Invitation.parse('NB1 192.168.1.3 $pin $nonce');
  final pairing = Pairing(invite.host, pin, token);

  Map<String, Object?> batch(int offset, List<String> ids) => {
    'kind': 'session',
    'protocol': 5,
    'seq': 0,
    'batch': {'offset': offset, 'total': 9},
    'grant': '04c4c89e-b4fb-48f2-b70d-1545d58085c7',
    'recipient': null,
    'permissions': ['read', 'history'],
    'bots': [
      for (final id in ids) {'id': id, 'name': id},
    ],
    'threads': [
      for (final id in ids)
        {
          'id': id,
          'messages': <Object>[],
          'tasks': <Object>[],
          'questions': <Object>[],
          'reply': null,
          'profile': {'color': '#123456', 'level': 5, 'shape': 'blob'},
        },
    ],
  };
  final first = batch(0, List.generate(8, (index) => 'bot$index'));
  final last = batch(8, ['bot8']);
  Stream<Frame> watch(List<Map<String, Object?>> frames, {bool close = true}) {
    messenger.setMockStreamHandler(
      connection,
      MockStreamHandler.inline(
        onListen: (_, events) {
          for (final frame in frames) {
            events.success(utf8.encode(jsonEncode(frame)));
          }
          if (close) events.endOfStream();
        },
      ),
    );
    return transport.watch(pairing);
  }

  test('A phone publishes only complete snapshots, including bots in later batches', () async {
    final snapshot = await watch([first, last]).single;
    if (snapshot is! Snapshot) fail('Expected a complete session');
    expect(snapshot.bots.keys, List.generate(9, (index) => 'bot$index'));
    expect(snapshot.session?.threads.keys, snapshot.bots.keys);
    expect(snapshot.profiles.keys, snapshot.bots.keys);
    expect(await watch([first]).isEmpty, isTrue);
    expect(request['versions'], [6, 5, 4, 3, 2, 1]);
  });

  test(
    'Group order spans batches and a foreign bot or mixed protocol is rejected',
    () async {
      final grouped = {
        ...first,
        'protocol': 6,
        'groups': [
          {
            'kind': 'pinned',
            'ids': ['bot8', 'bot0'],
          },
          {
            'kind': 'section',
            'name': 'Team',
            'ids': List.generate(7, (i) => 'bot${i + 1}'),
          },
        ],
      };
      final end = {...last, 'protocol': 6};
      final snapshot = await watch([grouped, end]).single;
      if (snapshot is! Snapshot) fail('Expected snapshot');
      expect(snapshot.groups.first.ids, ['bot8', 'bot0']);
      expect(snapshot.groups.last.name, 'Team');
      for (final frame in [
        last,
        {
          ...batch(8, ['outsider']),
          'protocol': 6,
        },
      ]) {
        await expectLater(
          watch([grouped, frame], close: false).first,
          throwsA(Problem.invalid),
        );
      }
    },
  );

  test('The next snapshot drops bots no longer shared and leaves the previous one intact', () async {
    final frames = await watch([
      first,
      last,
      {
        ...batch(0, []),
        'seq': 1,
        'batch': {'offset': 0, 'total': 0},
      },
    ]).toList();
    expect(frames, hasLength(2));
    if (frames case [Snapshot previous, Snapshot current]) {
      expect(previous.session?.threads, hasLength(9));
      expect(current.sequence, 1);
      expect(current.bots, isEmpty);
      expect(current.profiles, isEmpty);
      expect(current.session?.threads, isEmpty);
    } else {
      fail('Expected two complete sessions');
    }
  });

  test(
    'A missing, duplicate or mismatched batch cannot mix bots or permissions',
    () async {
      for (final part in [
        first,
        batch(8, ['bot0']),
        {...last, 'seq': 1},
        {...last, 'recipient': 'example.org'},
        {
          ...last,
          'permissions': ['read', 'history', 'send'],
        },
        {...last, 'grant': '04c4c89e-b4fb-48f2-b70d-1545d58085c8'},
      ]) {
        await expectLater(
          watch([first, part], close: false).first,
          throwsA(Problem.invalid),
        );
      }
      await expectLater(
        watch([last], close: false).first,
        throwsA(Problem.invalid),
      );
    },
  );

  tearDown(() {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockStreamHandler(connection, null);
  });

  test(
    'A pairing round-trips through the keychain and can be removed',
    () async {
      String? item;
      messenger.setMockMethodCallHandler(methods, (call) async {
        switch (call.method) {
          case 'save':
            if (call.arguments case String value) {
              item = value;
            } else {
              fail('Expected encoded keychain data');
            }
          case 'read':
            return item;
          case 'remove':
            item = null;
          default:
            fail('Unexpected call');
        }
        return null;
      });
      expect(await transport.read(), isNull);
      await transport.save(pairing);
      expect((await transport.read())?.encode(), pairing.encode());
      await transport.remove();
      expect(await transport.read(), isNull);
    },
  );

  test(
    'Camera denial, contention, startup failure and cancellation are distinct',
    () async {
      const labels = (prompt: 'Scan', cancel: 'Cancel');
      String? issue = 'permission';
      messenger.setMockMethodCallHandler(methods, (call) async {
        expect(call.method, 'scan');
        expect(call.arguments, {'prompt': 'Scan', 'cancel': 'Cancel'});
        if (issue case final code?) throw PlatformException(code: code);
        return null;
      });
      await expectLater(transport.scan(labels), throwsA(Problem.permission));
      issue = 'cameraBusy';
      await expectLater(transport.scan(labels), throwsA(Problem.cameraBusy));
      issue = 'camera';
      await expectLater(transport.scan(labels), throwsA(Problem.camera));
      issue = null;
      expect(await transport.scan(labels), isNull);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test(
      'The transport sends the correct platform on $platform and keeps the grant out of request bodies',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final sent = <String>[];
        messenger.setMockStreamHandler(
          connection,
          MockStreamHandler.inline(
            onListen: (arguments, events) {
              if (arguments case {
                'operation': String action,
                'body': String body,
                'host': String host,
                'pin': String identity,
              }) {
                expect(host, invite.host);
                expect(identity, base64.encode(List.filled(32, 1)));
                expect(body, isNot(contains(token)));
                final json = jsonDecode(body);
                if (action == 'pair') {
                  expect(arguments, isNot(contains('token')));
                  expect(json, {
                    ...request,
                    'invite': nonce,
                    'phone': platform == TargetPlatform.android
                        ? 'Android'
                        : 'iPhone',
                    'code': '123456',
                  });
                } else {
                  expect(arguments, containsPair('token', token));
                  expect(json, request);
                }
                final response = switch (action) {
                  'pair' => {
                    'kind': 'grant',
                    'protocol': 1,
                    'botNames': 1,
                    'token': token,
                  },
                  'bots' => {
                    'kind': 'bots',
                    'protocol': 1,
                    'botNames': 1,
                    'seq': 0,
                    'bots': <Object>[],
                  },
                  'forget' => {'kind': 'removed'},
                  _ => fail('Unexpected operation'),
                };
                sent.add(action);
                events.success(utf8.encode(jsonEncode(response)));
              } else {
                fail('Malformed channel arguments');
              }
            },
          ),
        );
        expect(await transport.pair(invite, '123456').first, token);
        expect(await transport.watch(pairing).first, isA<Snapshot>());
        await transport.forget(pairing);
        expect(sent, ['pair', 'bots', 'forget']);
      },
    );
  }
  test('An action keeps its channel until the native end event so the next answer cannot consume it', () async {
    const actions = EventChannel('newbot/action');
    late MockStreamHandlerEventSink response;
    void prepare() => messenger.setMockStreamHandler(
      actions,
      MockStreamHandler.inline(
        onListen: (_, events) {
          response = events;
          events.success(utf8.encode('{"kind":"accepted","ref":"8"}'));
        },
      ),
    );
    addTearDown(() => messenger.setMockStreamHandler(actions, null));
    var completed = false;
    prepare();
    final first = transport
        .act(pairing, {'kind': 'ignore'})
        .whenComplete(() => completed = true);
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    response.endOfStream();
    expect(await first, isA<Accepted>());
    prepare();
    final second = transport.act(pairing, {'kind': 'restore'});
    await Future<void>.delayed(Duration.zero);
    response.endOfStream();
    expect(await second, isA<Accepted>());
  });
  test('An action preserves the rejection from the computer after the channel closes', () async {
    const actions = EventChannel('newbot/action');
    messenger.setMockStreamHandler(
      actions,
      MockStreamHandler.inline(
        onListen: (_, events) {
          events.success(utf8.encode('{"kind":"error","error":"denied"}'));
          events.endOfStream();
        },
      ),
    );
    addTearDown(() => messenger.setMockStreamHandler(actions, null));
    await expectLater(
      transport.act(pairing, {'kind': 'answer'}),
      throwsA(Problem.denied),
    );
  });
  test(
    'An empty response reports a lost receipt, including when unpairing',
    () async {
      const actions = EventChannel('newbot/action');
      final empty = MockStreamHandler.inline(
        onListen: (arguments, events) => events.endOfStream(),
      );
      messenger.setMockStreamHandler(actions, empty);
      addTearDown(() => messenger.setMockStreamHandler(actions, null));
      messenger.setMockStreamHandler(connection, empty);
      await expectLater(
        transport.act(pairing, {'kind': 'lookup'}),
        throwsA(Problem.offline),
      );
      await expectLater(transport.forget(pairing), throwsA(Problem.offline));
    },
  );
  test('Bad bytes, rejected credentials and failed identity checks never yield bot names', () async {
    final replies = [
      (MockStreamHandlerEventSink sink) =>
          sink.success(Uint8List.fromList([255])),
      (MockStreamHandlerEventSink sink) =>
          sink.success(utf8.encode('{"kind":"error","error":"revoked"}')),
      (MockStreamHandlerEventSink sink) => sink.error(code: 'identity'),
    ];
    messenger.setMockStreamHandler(
      connection,
      MockStreamHandler.inline(
        onListen: (_, events) => replies.removeAt(0)(events),
      ),
    );
    for (final expected in [
      Problem.invalid,
      Problem.revoked,
      Problem.identity,
    ]) {
      await expectLater(transport.watch(pairing).first, throwsA(expected));
    }
  });
}
