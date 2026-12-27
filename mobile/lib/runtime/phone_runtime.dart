import 'dart:async';
import 'dart:convert';

import 'package:new_bot_mobile/runtime/organization.dart';
import 'package:new_bot_mobile/runtime/online.dart';
import 'package:new_bot_mobile/runtime/accounts.dart';

import 'package:flutter/foundation.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';

enum LocalFailure {
  cloud,
  permission,
  unavailable,
  storage,
  tooLong,
  interrupted,
}

final class PhoneRuntime extends ChangeNotifier {
  PhoneRuntime(this.store, this._generate) {
    for (final profile in store.bots) {
      phone
          .thread(Bot(profile.id, profile.name))
          .load(profile.draft, store.history(profile.id, limit: 60));
    }
  }
  final PhoneStore store;
  late final organization = Organization(store, notifyListeners);
  final Device phone = Device.phone();
  final Stream<String> Function(String) _generate;
  DateTime? _restoreBy(String id) {
    final stamp = int.tryParse(store.option('restoreBy/$id') ?? '');
    return stamp == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(stamp, isUtc: true);
  }

  List<({Bot bot, DateTime until})> get recoverable => [
    for (final profile in store.bots)
      if (_restoreBy(profile.id) case final until?
          when until.isAfter(DateTime.now()))
        (bot: Bot(profile.id, profile.name), until: until),
  ];
  bool dismiss(String id) {
    if (id == 'chief' ||
        active == id ||
        hasIndividualService(id) ||
        _restoreBy(id) != null ||
        store.handoffs.forBot(id).any(isPending)) {
      return false;
    }
    change(
      'restoreBy/$id',
      DateTime.now()
          .add(const Duration(days: 7))
          .millisecondsSinceEpoch
          .toString(),
    );
    return true;
  }

  void restore(String id) {
    if (recoverable.any((item) => item.bot.id == id)) {
      change('restoreBy/$id', '');
    }
  }

  List<Bot> get bots => store.bots
      .where((profile) => _restoreBy(profile.id) == null)
      .map(
        (row) => Bot(
          row.id,
          row.name,
          int.tryParse(store.option('style/${row.id}') ?? '') ?? 0,
          store.option('avatar/${row.id}'),
          store.level(row.id),
          int.tryParse(store.option('color/${row.id}') ?? ''),
        ),
      )
      .toList();
  late bool useBotColor = store.option('bubble') == 'bot';
  bool shortTask = false;
  String? active;
  String? failureBot;
  LocalFailure? failure;
  String partial = '';
  String sending = '';
  StreamIterator<String>? _generation;
  bool _revoked = false;
  Online? _online;
  (String, String)? _destination;
  (String, String)? _route(String id) {
    final direct = models.legacy(id);
    if (direct != null) return (id, direct);
    final current = models.choice(id) ?? models.main;
    return current.offline ? null : (current.account, current.model);
  }

  late final ModelBook models = ModelBook(store, () {
    if (active case final id? when _route(id) != _destination) {
      stop();
    }
    notifyListeners();
  });
  String? recipient(String id) => models.recipient(id);
  bool hasIndividualService(String id) =>
      models.legacy(id) != null || models.choice(id)?.offline == false;
  bool ready(String id) => recipient(id) != null || allowed;

  bool get allowed => !_revoked && store.allowed;

  void allow(bool enabled) {
    if (!enabled) {
      _revoked = true;
      if (_destination == null) stop();
    }
    store.allowed = enabled;
    _revoked = !enabled;
    failure = null;
    notifyListeners();
  }

  void language(String? language) {
    store.language = language;
    notifyListeners();
  }

  void change(String key, String value) {
    store.setOption(key, value);
    if (key == 'bubble') useBotColor = value == 'bot';
    notifyListeners();
  }

  void refresh(String id, {bool earlier = false}) {
    final thread = phone.thread(Bot(id, ''));
    thread.load(
      thread.draft,
      store.history(id, limit: thread.history.length + (earlier ? 60 : 2)),
    );
    notifyListeners();
  }

  void saveBot(
    String? id,
    String name,
    String duty,
    String memory, {
    int? style,
    String? group,
    int? color,
    bool clearPhoto = false,
    ({Choice? choice})? model,
  }) {
    final botId = id ?? DateTime.now().microsecondsSinceEpoch.toString();
    void save(String? encoded) => store.saveBot(
      id: botId,
      name: name,
      duty: duty,
      memory: memory,
      options: {
        'models': ?encoded,
        if (style != null) 'style/$botId': '$style',
        'group/$botId': ?group,
        if (color != null) 'color/$botId': '$color',
        if (clearPhoto) 'avatar/$botId': '',
      },
    );
    if (model != null) {
      models.select(botId, model.choice, save: save);
    } else {
      save(null);
      notifyListeners();
    }
  }

  void edit(String id, String text) {
    final thread = phone.thread(Bot(id, ''));
    thread.draft = text;
    try {
      store.draft(id, text);
      if (failureBot == id && failure != null) {
        failure = null;
        notifyListeners();
      }
    } on Exception {
      _failed(id, LocalFailure.storage);
    }
  }

  void _failed(String id, LocalFailure issue) {
    failureBot = id;
    failure = issue;
    notifyListeners();
  }

  Future<void> send(String id, {bool task = false}) async {
    if (active != null || _restoreBy(id) != null) return;
    final thread = phone.thread(Bot(id, ''));
    final input = thread.draft;
    if (input.trim().isEmpty) return;
    final target = recipient(id);
    final image = store.option('image/$id');
    if (image != null && image.isNotEmpty && target == null) {
      return _failed(id, LocalFailure.cloud);
    }
    if (!ready(id)) return _failed(id, LocalFailure.permission);
    final bot = store.bots.singleWhere((row) => row.id == id);
    final history = store.history(id, limit: 60);
    String encode() => jsonEncode({
      'task': task
          ? 'Complete the short writing task. Return only the result.'
          : 'Reply to the latest message.',
      'name': bot.name,
      'duty': bot.duty,
      'memory': bot.memory,
      if (store.option('summary/$id') case final note? when note.isNotEmpty)
        'summary': note,
      'history': history
          .map(
            (message) => {message.isUser ? 'user' : 'assistant': message.text},
          )
          .toList(),
      'message': input,
    });
    var prompt = encode();
    while (prompt.length > 12000 && history.isNotEmpty) {
      history.removeRange(0, history.length >= 2 ? 2 : 1);
      prompt = encode();
    }
    if (prompt.length > 12000) return _failed(id, LocalFailure.tooLong);
    sending = input;
    shortTask = task;
    _destination = _route(id);
    active = id;
    failure = null;
    partial = '';
    notifyListeners();
    if (active != id || !ready(id)) return;
    Stream<String> online() async* {
      final provider = await models.provider(id);
      if (active != id || target != recipient(id)) return;
      _online = provider;
      yield* provider.reply(
        prompt,
        image: image == '' ? null : image,
        usage: (count) => store.setOption(
          'tokens/$id',
          '${count + (int.tryParse(store.option("tokens/$id") ?? "") ?? 0)}',
        ),
      );
    }

    final generation = StreamIterator(
      target == null ? _generate(prompt) : online(),
    );
    _generation = generation;
    try {
      while (await generation.moveNext()) {
        if (_generation != generation || !ready(id)) return;
        partial = generation.current;
        notifyListeners();
      }
      if (_generation != generation || !ready(id)) return;
      if (partial.trim().isEmpty) throw LocalFailure.unavailable;
      try {
        store.finish(id, input, partial, task: task);
        if (image != null && store.option('image/$id') == image) {
          store.setOption('image/$id', '');
        }
        thread.load(
          thread.draft == input ? '' : thread.draft,
          store.history(id, limit: thread.history.length + 2),
        );
      } on Exception {
        throw LocalFailure.storage;
      }
    } on Object catch (error) {
      if (_generation == generation) {
        _recover(id);
        _failed(
          id,
          target != null && error != LocalFailure.storage
              ? LocalFailure.cloud
              : error is LocalFailure
              ? error
              : LocalFailure.unavailable,
        );
      }
    } finally {
      if (_generation == generation) {
        _generation = null;
        _online = null;
        active = null;
        partial = '';
        notifyListeners();
      }
    }
  }

  void _recover(String id) {
    try {
      if (partial.isNotEmpty) store.keep(id, partial, kind: 'unfinished');
      if (phone.thread(Bot(id, '')).draft != sending) store.keep(id, sending);
    } on Exception {
      _failed(id, LocalFailure.storage);
    }
  }

  void stop() {
    final id = active;
    if (id == null) return;
    _recover(id);
    _online?.cancel();
    _online = null;
    unawaited(_generation?.cancel());
    _generation = null;
    active = null;
    partial = '';
    _failed(id, LocalFailure.interrupted);
  }

  @override
  void dispose() {
    _online?.cancel();
    _online = null;
    unawaited(_generation?.cancel());
    _generation = null;
    phone.dispose();
    super.dispose();
  }
}
