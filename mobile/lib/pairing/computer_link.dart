import 'dart:async';
import 'dart:math';
import 'dart:convert';

import 'package:new_bot_mobile/storage/phone_store.dart';
import 'package:new_bot_mobile/pairing/session.dart';

import 'package:flutter/foundation.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/pairing/phone_transport.dart';
import 'package:new_bot_mobile/pairing/protocol.dart';

final class ComputerLink extends ChangeNotifier {
  ComputerLink(this._transport, {this.store, this.contains});
  final PhoneStore? store;
  final bool Function(String pin)? contains;
  Session? _session;
  Session? get session => _session;
  String? _identity;
  bool _acting = false;
  bool get acting => _acting;
  int get generation => _generation;

  void rename(String name) {
    final target = _computer;
    if (target == null || name.trim().isEmpty) return;
    store?.rename(target.id, name.trim());
    target.name = name.trim();
    notifyListeners();
  }

  Thread openChat(Bot bot) {
    final thread = _computer!.thread(bot)..open();
    final last = thread.history.lastOrNull?.sequence;
    if (last != null && _identity != null) {
      store?.setOption('read/$_identity/${bot.id}', '$last');
    }
    return thread;
  }

  void edit(String id, String text) {
    final identity = _identity;
    if (identity == null || _pairing == null) return;
    _computer?.thread(Bot(id, '')).draft = text;
    store?.editRemote(identity, id, text);
  }

  final _liveQueue = <String>{};
  String queued(String id) => _identity == null
      ? ''
      : store?.remoteDraft('$_identity/queued', id) ?? '';
  bool waiting(String id) => _liveQueue.contains(id);
  void enqueue(String id) {
    final draft = computer?.thread(Bot(id, '')).draft ?? '';
    if (_identity == null ||
        store == null ||
        !can('send') ||
        session?.recipient == null ||
        draft.trim().isEmpty ||
        session?.threads[id]?.reply == null) {
      throw Problem.invalid;
    }
    final text = [if (queued(id).isNotEmpty) queued(id), draft].join('\n');
    if (text.length > 2000) throw Problem.invalid;
    store!.editRemote('$_identity/queued', id, text);
    edit(id, '');
    _liveQueue.add(id);
    notifyListeners();
  }

  void cancelQueue(String id) {
    _liveQueue.remove(id);
    final text = queued(id);
    final draft = computer?.thread(Bot(id, '')).draft ?? '';
    if (text.isNotEmpty) {
      edit(id, [text, if (draft.isNotEmpty) draft].join('\n'));
      store?.editRemote('$_identity/queued', id, '');
    }
    notifyListeners();
  }

  Future<void> _drain() async {
    if (acting || !can('send') || session?.recipient == null) return;
    final idle = _liveQueue
        .where(
          (id) =>
              session?.threads[id] != null &&
              session?.threads[id]?.reply == null,
        )
        .firstOrNull;
    if (idle == null) return;
    _liveQueue.remove(idle);
    try {
      await send(idle, fromQueue: true);
    } on Exception {
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> send(
    String id, {
    int? quote,
    String? taskQuote,
    bool historical = false,
    bool fromQueue = false,
    bool free = false,
    Question? question,
    String? answer,
  }) async {
    final target = _computer;
    final identity = _identity;
    final database = store;
    if (target == null || identity == null || database == null || _acting) {
      throw Problem.offline;
    }
    final thread = target.thread(Bot(id, ''));
    final text = fromQueue ? queued(id) : answer ?? thread.draft;
    final delivery = fromQueue ? '$identity/queued' : identity;
    if (text.trim().isEmpty || text.length > 2000) throw Problem.invalid;
    final action = <String, Object>{
      'kind': question == null ? 'send' : 'answer',
      'botId': id,
      'text': text,
      'quote': ?quote,
      'taskQuote': ?taskQuote,
      if (historical) 'historical': true,
      if (free) 'free': true,
      if (question == null && can('core')) 'useDuty': true,
      if (question != null) ...{'seq': question.seq, 'at': question.at},
    };
    final operation = database.operation(
      delivery,
      id,
      jsonEncode(action),
      operationId(),
    );
    final response = await act({...action, 'operation': operation});
    if (response is! Accepted) throw Problem.invalid;
    database.received(delivery, id, operation, answer == null ? text : null);
    if (question != null) database.markGuide('decide');
    if (!fromQueue && answer == null && thread.draft == text) {
      thread.load('', thread.history);
    }
    notifyListeners();
  }

  bool can(String permission) =>
      session?.permissions.contains(permission) == true;
  Future<PanelPage> inspect(
    String bot,
    String section, {
    String? id,
    int? before,
    String? query,
  }) async {
    final result = await act({
      'kind': 'inspect',
      'section': section,
      'botId': bot,
      'id': ?id,
      'before': ?before,
      'query': ?query,
    });
    if (result is! PanelPage) throw Problem.invalid;
    return result;
  }

  Future<Frame> act(Map<String, Object> action) async {
    final paired = _pairing;
    final generation = _generation;
    if (_acting) throw Problem.busy;
    if (paired == null || _online == null || _session == null) {
      throw Problem.offline;
    }
    _acting = true;
    notifyListeners();
    try {
      final frame = await _transport.act(paired, action);
      if (generation != _generation) throw Problem.offline;
      return frame;
    } on Problem catch (error) {
      if (generation == _generation &&
          (error == Problem.revoked || error == Problem.identity)) {
        _failed(error);
      }
      rethrow;
    } finally {
      _acting = false;
      if (!_disposed) {
        notifyListeners();
        if (_liveQueue.isNotEmpty) unawaited(_drain());
      }
    }
  }

  final PhoneTransport _transport;
  Device? _computer;
  Device? get computer => _computer;
  Connection? _online;
  Pairing? _pairing;
  StreamSubscription<Frame>? _stream;
  StreamIterator<String>? _pending;
  bool get canCancel => _pending != null;
  Future<void> cancelPair() async => _pending?.cancel();
  Timer? _retry;
  int _attempt = 0;
  int _generation = 0;
  bool _disposed = false;
  bool _paused = false;
  Map<String, Bot> _profiles = const {};
  Bot bot(String id) => _profiles[id] ?? Bot(id, _names[id] ?? "");
  Map<String, String> _names = const {};
  Map<String, String> get names => _names;
  Problem? _problem;
  Problem? get problem => _problem;
  String? _code;
  String? get code => _code;
  bool _busy = false;
  bool get busy => _busy;
  bool get canReconnect =>
      _pairing != null &&
      _problem != Problem.identity &&
      _problem != Problem.upgrade;
  Future<String?> scan(ScanLabels labels) => _transport.scan(labels);

  Future<void> restore() async {
    if (_busy || _computer != null) return;
    _busy = true;
    _problem = null;
    try {
      final saved = await _transport.read();
      if (saved != null && !_disposed) _attach(saved);
    } on Exception {
      _problem = Problem.storage;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool get needsUnlock => _computer == null && _problem == Problem.storage;

  Future<void> pair(Invitation invite) async {
    if (_busy || _computer != null || needsUnlock) return;
    _busy = true;
    _problem = null;
    if (contains?.call(invite.pin) == true) {
      _problem = Problem.duplicate;
      _busy = false;
      notifyListeners();
      return;
    }
    final digits = Random.secure().nextInt(1000000).toString().padLeft(6, '0');
    final pending = StreamIterator(_transport.pair(invite, digits));
    _pending = pending;
    _code = digits;
    notifyListeners();
    try {
      if (!await pending.moveNext()) return;
      final token = pending.current;
      _pending = null;
      notifyListeners();
      await pending.cancel();
      final saved = Pairing(invite.host, invite.pin, token);
      try {
        await _transport.save(saved);
      } on Exception {
        try {
          await _transport.forget(saved);
        } on Problem {
          throw Problem.storage;
        }
        throw Problem.storage;
      }
      if (!_disposed) _attach(saved);
    } on Problem catch (error) {
      _problem = error;
    } finally {
      _busy = false;
      _pending = null;
      _code = null;
      if (!_disposed) notifyListeners();
    }
  }

  void _attach(Pairing pairing) {
    _pairing = pairing;
    _computer = Device.mac(pairing.pin)..name = store?.label(pairing.pin);
    reconnect();
  }

  void _stop() {
    _liveQueue.clear();
    _generation++;
    _retry?.cancel();
    unawaited(_stream?.cancel());
    _stream = null;
    _online?.disconnect();
    _online = null;
    _names = const {};
    _profiles = const {};
    _session = null;
    _computer?.clearShared();
  }

  void reconnect() {
    final pairing = _pairing;
    if (pairing == null || _paused || _disposed || !canReconnect) return;
    _stop();
    final generation = _generation;
    _problem = null;
    var next = 0;
    _stream = _transport
        .watch(pairing)
        .listen(
          (frame) {
            if (generation != _generation) return;
            if (frame is Snapshot) {
              if (frame.sequence < next) return;
              if (frame.sequence != next) {
                _failed(Problem.invalid);
                return;
              }
              next++;
              _online ??= _computer?.connect();
              _names = frame.bots;
              _profiles = frame.profiles;
              _session = frame.session;
              _computer?.discardExcept(frame.session?.threads.keys ?? const []);
              if (frame.session case final session?) {
                final identity = '${pairing.pin}/${session.grant}';
                if (_identity != null && identity != _identity) {
                  _failed(Problem.identity);
                  return;
                }
                _identity = identity;
                int active = 0;
                int pending = 0;
                for (final item in session.threads.entries) {
                  final current = _computer?.thread(Bot(item.key, ''));
                  if (current == null) continue;
                  final messages = item.value;
                  final position = 'read/$identity/${item.key}';
                  final through = int.tryParse(store?.option(position) ?? '');
                  current.sync(
                    store?.remoteDraft(identity, item.key) ?? current.draft,
                    messages.messages,
                    readThrough: through,
                  );
                  final latest = messages.messages.lastOrNull?.sequence;
                  if (latest != null &&
                      (current.isOpen || through == null) &&
                      latest != through) {
                    store?.setOption(position, '$latest');
                  }
                  active += messages.tasks
                      .where(
                        (task) =>
                            task.status == 'running' ||
                            task.status == 'waiting',
                      )
                      .length;
                  pending += messages.questions.length;
                }
                _computer?.refresh(active, pending);
              } else {
                _computer?.refresh(0, 0);
              }
              _attempt = 0;
              notifyListeners();
              unawaited(_drain());
              return;
            }
            _failed(frame is Failure ? frame.error : Problem.invalid);
          },
          onError: (Object error) {
            if (generation == _generation) {
              _failed(error is Problem ? error : Problem.offline);
            }
          },
          onDone: () {
            if (generation == _generation) _failed(Problem.offline);
          },
        );
    notifyListeners();
  }

  void _failed(Problem issue) {
    _stop();
    _problem = issue;
    if (issue == Problem.revoked) {
      _pairing = null;
      unawaited(_erase());
    } else if ((issue == Problem.offline || issue == Problem.invalid) &&
        !_paused) {
      _retry = Timer(Duration(seconds: 1 << min(_attempt++, 5)), reconnect);
    }
    notifyListeners();
  }

  Future<bool> _erase() async {
    _computer?.discardExcept(const []);
    try {
      if (_computer case final target?) store?.clearComputer(target.id);
      _identity = null;
      await _transport.remove();
      return true;
    } on Exception {
      _problem = Problem.storage;
      if (!_disposed) notifyListeners();
      return false;
    }
  }

  Future<bool> forget() async {
    if (_busy) return false;
    final saved = _pairing;
    final online = _online != null;
    _busy = true;
    _stop();
    notifyListeners();
    var confirmed = saved == null;
    if (saved != null && online) {
      try {
        await _transport.forget(saved);
        confirmed = true;
      } on Problem catch (error) {
        confirmed = error == Problem.revoked;
      }
    }
    if (await _erase()) {
      _pairing = null;
      _computer?.dispose();
      _computer = null;
      _problem = null;
    }
    _busy = false;
    if (!_disposed) notifyListeners();
    return confirmed;
  }

  void pause() {
    _paused = true;
    _stop();
    if (_pairing != null) _problem ??= Problem.offline;
    notifyListeners();
  }

  void resume() {
    _paused = false;
    if (_busy) return;
    if (needsUnlock) {
      unawaited(restore());
      return;
    }
    reconnect();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(cancelPair());
    _stop();
    _computer?.dispose();
    super.dispose();
  }
}

String operationId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}
