import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:new_bot_mobile/app.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/pairing/computer_link.dart';
import 'package:new_bot_mobile/pairing/protocol.dart';
import 'package:new_bot_mobile/pairing/remote_chat.dart';
import 'package:new_bot_mobile/pairing/session.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';

import 'computer_link_test.dart' show TestTransport, invite;

class _Delayed extends TestTransport {
  var accepted = Completer<Frame>();
  @override
  Future<Frame> act(Pairing pairing, Map<String, Object> action) {
    actions.add(action);
    return accepted.future;
  }
}

Message message(int seq, String text, {bool mine = true}) => (
  id: '$seq',
  sequence: seq,
  text: text,
  isUser: mine,
  at: null,
  model: null,
);
Snapshot snapshot(
  int seq,
  List<Message> messages, {
  List<Progress> tasks = const [],
  Reply? reply,
}) => Snapshot(
  seq,
  {'chief': 'Main'},
  (
    grant: 'one',
    recipient: 'example.org',
    permissions: {'read', 'send'},
    threads: {
      'chief': (messages: messages, tasks: tasks, questions: [], reply: reply),
    },
  ),
);

void main() {
  late _Delayed transport;
  late ComputerLink link;
  late StreamController<Frame> feed;
  Future<void> open(WidgetTester tester, Snapshot initial) async {
    final store = PhoneStore.open(':memory:');
    addTearDown(store.close);
    transport = _Delayed();
    link = ComputerLink(transport, store: store);
    addTearDown(link.dispose);
    await link.pair(invite);
    feed = transport.feeds.single..add(initial);
    final device = link.computer!;
    await tester.pumpWidget(
      NewBot(
        home: RemoteChat(
          link: link,
          bot: Bot.chief,
          device: device,
          devices: [device],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> send(WidgetTester tester) async {
    await tester.enterText(find.byType(EditableText), '你好');
    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Reconnecting never shows the Wi-Fi error for an ordinary return to chat',
    (tester) async {
      await open(tester, snapshot(0, [message(1, 'First')]));
      link.pause();
      link.resume();
      await tester.pump();
      expect(find.textContaining('Check Wi-Fi'), findsNothing);
      expect(find.textContaining('Offline'), findsNothing);
      expect(find.text('First'), findsNothing);
      transport.feeds.last.add(snapshot(0, [message(2, 'Back')]));
      await tester.pumpAndSettle();
      expect(find.text('Back'), findsOneWidget);
    },
  );

  testWidgets(
    'A brief outage restores chat and drafts without showing a failure or resending',
    (tester) async {
      await open(tester, snapshot(0, [message(1, 'First')]));
      await tester.enterText(find.byType(EditableText), 'Draft');
      feed.addError(Problem.offline);
      await tester.pump();
      expect(find.textContaining('Check Wi-Fi'), findsNothing);
      expect(find.textContaining('Offline'), findsNothing);
      expect(find.text('First'), findsNothing);
      expect(link.session, isNull);
      await tester.pump(const Duration(milliseconds: 700));
      expect(transport.feeds, hasLength(2));
      transport.feeds.last.add(snapshot(0, [message(2, 'Back')]));
      await tester.pumpAndSettle();
      expect(find.text('Back'), findsOneWidget);
      expect(find.text('Draft'), findsOneWidget);
      expect(transport.actions, isEmpty);
      await tester.pump(const Duration(seconds: 10));
      expect(link.problem, isNull);
      expect(transport.feeds, hasLength(2));
      await tester.pumpWidget(const SizedBox());
      link.pause();
    },
  );

  testWidgets(
    'A prolonged outage shows one persistent retry option and allows immediate recovery',
    (tester) async {
      await open(tester, snapshot(0, []));
      unawaited(feed.close());
      await tester.pump();
      await tester.pump(const Duration(seconds: 7));
      await tester.pump();
      expect(find.textContaining('Check Wi-Fi'), findsOneWidget);
      transport.feeds.last.addError(Problem.offline);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Check Wi-Fi'), findsOneWidget);
      final count = transport.feeds.length;
      await tester.tap(find.text('Reconnect'));
      await tester.pump();
      expect(transport.feeds, hasLength(count + 1));
      transport.feeds.last.add(snapshot(0, [message(3, 'Restored')]));
      await tester.pumpAndSettle();
      expect(find.text('Restored'), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(transport.feeds, hasLength(count + 1));
      expect(find.textContaining('Check Wi-Fi'), findsNothing);
    },
  );

  Finder bubbles() =>
      find.descendant(of: find.byType(Bubble), matching: find.text('你好'));
  test(
    'Unconfirmed history stays bounded and is discarded on disconnect',
    () async {
      final store = PhoneStore.open(':memory:');
      addTearDown(store.close);
      final host = TestTransport();
      final connection = ComputerLink(host, store: store);
      addTearDown(connection.dispose);
      await connection.pair(invite);
      host.feeds.single.add(snapshot(0, []));
      await Future<void>.delayed(Duration.zero);
      for (var index = 0; index <= maxRecentMessages; index++) {
        connection.edit('chief', 'Note $index');
        await connection.send('chief');
      }
      final pending = connection.outgoing('chief');
      expect(pending, hasLength(maxRecentMessages));
      expect(pending.first.text, 'Note 1');
      connection.pause();
      expect(connection.outgoing('chief'), isEmpty);
      connection.resume();
      host.feeds.last.add(
        snapshot(0, [message(22, 'Note $maxRecentMessages')]),
      );
      await Future<void>.delayed(Duration.zero);
      expect(connection.outgoing('chief'), isEmpty);
      expect(
        connection.computer!.thread(Bot.chief).history.single.text,
        'Note $maxRecentMessages',
      );
    },
  );
  testWidgets(
    'A sent message is visible before the receipt and remains until the matching snapshot',
    (tester) async {
      await open(tester, snapshot(0, []));
      await send(tester);
      expect(bubbles().hitTestable(), findsOneWidget);
      expect(link.computer!.thread(Bot.chief).draft, isEmpty);
      transport.accepted.complete(Accepted('run'));
      await tester.pumpAndSettle();
      expect(bubbles().hitTestable(), findsOneWidget);
      expect(link.computer!.thread(Bot.chief).draft, isEmpty);
      feed.add(snapshot(1, []));
      await tester.pumpAndSettle();
      expect(bubbles(), findsOneWidget);
      feed.add(snapshot(2, [message(4, '你好'), message(5, '收到', mine: false)]));
      await tester.pumpAndSettle();
      expect(bubbles(), findsOneWidget);
      expect(find.text('收到'), findsOneWidget);
      expect(transport.actions, hasLength(1));
      feed.add(snapshot(3, []));
      await tester.pumpAndSettle();
      expect(bubbles(), findsNothing);
    },
  );
  testWidgets(
    'Retyping the same text during delivery preserves the next draft across sync',
    (tester) async {
      await open(tester, snapshot(0, []));
      await send(tester);
      await tester.enterText(find.byType(EditableText), '你好');
      transport.accepted.complete(Accepted('run'));
      await tester.pumpAndSettle();
      feed.add(snapshot(1, [message(1, '你好')]));
      await tester.pumpAndSettle();
      expect(link.computer!.thread(Bot.chief).draft, '你好');
      expect(bubbles(), findsOneWidget);
    },
  );
  testWidgets(
    'An earlier identical message and a snapshot arriving before acknowledgement stay distinct',
    (tester) async {
      await open(tester, snapshot(0, [message(1, '你好')]));
      await send(tester);
      expect(bubbles(), findsNWidgets(2));
      feed.add(snapshot(1, [message(1, '你好'), message(2, '你好')]));
      await tester.pumpAndSettle();
      transport.accepted.complete(Accepted('run'));
      await tester.pumpAndSettle();
      expect(bubbles(), findsNWidgets(2));
      link.pause();
      await tester.pumpAndSettle();
      expect(bubbles(), findsNothing);
    },
  );
  testWidgets(
    'Retrying after losing a receipt never adds a second copy of an already synced message',
    (tester) async {
      await open(tester, snapshot(0, []));
      await send(tester);
      transport.accepted.completeError(Problem.offline);
      await tester.pumpAndSettle();
      feed.add(snapshot(1, [message(1, '你好')]));
      await tester.pumpAndSettle();
      transport.accepted = Completer<Frame>();
      await send(tester);
      transport.accepted.complete(Accepted('same'));
      await tester.pumpAndSettle();
      expect(
        transport.actions.last['operation'],
        transport.actions.first['operation'],
      );
      expect(bubbles(), findsOneWidget);
    },
  );
  testWidgets(
    'A rejected message returns to the draft without a false sent bubble',
    (tester) async {
      await open(tester, snapshot(0, []));
      await send(tester);
      transport.accepted.completeError(Problem.denied);
      await tester.pumpAndSettle();
      expect(bubbles(), findsNothing);
      expect(link.computer!.thread(Bot.chief).draft, '你好');
    },
  );
  testWidgets('Recent task results do not displace the latest chat message', (
    tester,
  ) async {
    await open(
      tester,
      snapshot(
        0,
        [message(6, '你好')],
        tasks: [
          (
            id: 'task',
            title: 'Report',
            status: 'done',
            step: 1,
            stopping: false,
            result: 'Row\n' * 90,
          ),
        ],
      ),
    );
    expect(bubbles().hitTestable(), findsOneWidget);
  });
  testWidgets('The live computer reply renders Markdown as it arrives', (
    tester,
  ) async {
    await open(
      tester,
      snapshot(0, [], reply: (id: 'run', text: '## Progress\n\n**Ready**')),
    );
    expect(find.text('Progress', findRichText: true), findsWidgets);
    expect(find.text('Ready', findRichText: true), findsWidgets);
  });
}
