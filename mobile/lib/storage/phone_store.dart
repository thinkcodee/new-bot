import 'dart:io';

import 'dart:convert';

import 'package:new_bot_mobile/pairing/session.dart';

import 'package:new_bot_mobile/devices/device.dart';
import 'package:sqlite3/sqlite3.dart';

class NewerDatabase implements Exception {}

enum LocalEngine {
  system(1),
  qwen(2);

  const LocalEngine(this.grant);
  final int grant;
}

typedef UsageBucket = ({String bot, int bucket, bool? task, int count});

typedef Profile = ({
  String id,
  String name,
  String draft,
  String duty,
  String memory,
});

final class PhoneStore {
  PhoneStore._(this._database, this.engine);
  final LocalEngine engine;
  final Database _database;
  late final handoffs = HandoffStore(_database);

  factory PhoneStore.open(
    String path, {
    LocalEngine engine = LocalEngine.system,
  }) {
    final database = sqlite3.open(path);
    final store = PhoneStore._(database, engine);
    try {
      final version = database.userVersion;
      if (version > 6) throw NewerDatabase();
      if (version == 0 &&
          database
              .select("SELECT name FROM sqlite_master WHERE type='table'")
              .isNotEmpty) {
        throw const FormatException('Unrecognized database');
      }
      if (version < 6) {
        if (version > 0) {
          final target = File('$path.v$version');
          final backup = File(
            '${target.path}.${DateTime.now().microsecondsSinceEpoch}',
          );
          database.execute('VACUUM INTO ?', [backup.path]);
          if (!target.existsSync()) backup.renameSync(target.path);
        }
        store._transaction(() {
          if (version < 2) {
            if (version == 0) {
              database.execute("""
              CREATE TABLE bots(id TEXT PRIMARY KEY,name TEXT NOT NULL,draft TEXT NOT NULL);
              INSERT INTO bots VALUES ('chief','',''),('secretary','','');
            """);
            }
            database.execute("""
            ALTER TABLE bots ADD COLUMN duty TEXT NOT NULL DEFAULT '';
            ALTER TABLE bots ADD COLUMN memory TEXT NOT NULL DEFAULT '';
            CREATE TABLE messages(seq INTEGER PRIMARY KEY, bot TEXT NOT NULL REFERENCES bots(id), sender INTEGER NOT NULL, body TEXT NOT NULL);
            CREATE INDEX by_bot ON messages(bot,seq);
            CREATE TABLE preferences(id INTEGER PRIMARY KEY CHECK(id=1), allowed INTEGER NOT NULL,language TEXT);
            INSERT INTO preferences VALUES(1,0,NULL);
          """);
            if (store.bots.isEmpty) throw const FormatException('Missing bots');
          }
          if (version < 5) {
            if (version < 3) {
              database.execute("""
            CREATE TABLE remote(identity TEXT,bot TEXT,body TEXT NOT NULL,operation TEXT,request TEXT,PRIMARY KEY(identity,bot));
            CREATE TABLE labels(pin TEXT PRIMARY KEY,name TEXT NOT NULL);
          """);
            }
            if (version < 4) store.handoffs.create();
            database.execute('''
          CREATE TABLE notes(id INTEGER PRIMARY KEY AUTOINCREMENT,bot TEXT REFERENCES bots(id),kind TEXT NOT NULL,body TEXT NOT NULL,at INTEGER NOT NULL);
          CREATE INDEX my_notes ON notes(bot,id);
          CREATE TABLE options(key TEXT PRIMARY KEY,value TEXT NOT NULL);
          ALTER TABLE handoffs ADD COLUMN anchor INTEGER;
          ALTER TABLE messages ADD COLUMN at INTEGER;
          ''');
          }
          database.execute('''
            ALTER TABLE messages ADD COLUMN task INTEGER;
            CREATE INDEX recent_tasks ON messages(seq) WHERE task=1;
            CREATE INDEX completed_usage ON messages(at,bot,task) WHERE sender=0;
          ''');
          database.userVersion = 6;
        });
      }
      database.execute('PRAGMA foreign_keys=ON');
      return store;
    } catch (_) {
      database.close();
      rethrow;
    }
  }

  void _transaction(void Function() work) {
    _database.execute('BEGIN IMMEDIATE');
    try {
      work();
      _database.execute('COMMIT');
    } catch (_) {
      _database.execute('ROLLBACK');
      rethrow;
    }
  }

  List<Profile> get bots => [
    for (final row in _database.select('SELECT * FROM bots ORDER BY rowid'))
      if (row case {
        'id': String id,
        'name': String name,
        'draft': String draft,
        'duty': String duty,
        'memory': String memory,
      })
        (id: id, name: name, draft: draft, duty: duty, memory: memory)
      else
        throw const FormatException('Invalid bot'),
  ];

  void saveBot({
    required String id,
    required String name,
    required String duty,
    required String memory,
    Map<String, String> options = const {},
  }) => _transaction(() {
    options.forEach(setOption);
    _database.execute(
      """
      INSERT INTO bots(id,name,draft,duty,memory) VALUES(?,?,'',?,?)
      ON CONFLICT(id) DO UPDATE SET name=excluded.name,duty=excluded.duty,memory=excluded.memory
    """,
      [id, name, duty, memory],
    );
  });

  void draft(String id, String text) =>
      _database.execute('UPDATE bots SET draft=? WHERE id=?', [text, id]);

  String? get language => switch (_database
      .select('SELECT language FROM preferences')
      .single['language']) {
    'en' => 'en',
    'zh' => 'zh',
    _ => null,
  };
  set language(String? value) => _database.execute(
    'UPDATE preferences SET language=? WHERE id=1',
    [value],
  );

  bool get allowed =>
      _database
          .select('SELECT allowed FROM preferences WHERE id=1')
          .single['allowed'] ==
      engine.grant;
  set allowed(bool value) => _database.execute(
    'UPDATE preferences SET allowed=? WHERE id=1',
    [value ? engine.grant : 0],
  );

  String? option(String key) =>
      _database.select('SELECT value FROM options WHERE key=?', [
            key,
          ]).firstOrNull?['value']
          as String?;
  void setOption(String key, String value) => _database.execute(
    'INSERT OR REPLACE INTO options VALUES(?,?)',
    [key, value],
  );
  void setOptions(Map<String, String> values) => _transaction(() {
    values.forEach(setOption);
  });
  List<Note> notes(String bot, {String query = '', String? kind}) => [
    for (final row in _database.select(
      'SELECT * FROM notes WHERE bot=? AND (? IS NULL OR kind=?) AND instr(lower(body),lower(?))>0 ORDER BY id DESC',
      [bot, kind, kind, query],
    ))
      (
        id: row['id'] as int,
        kind: row['kind'] as String,
        body: row['body'] as String,
        at: row['at'] as int,
      ),
  ];
  void keep(String bot, String text, {String kind = 'note'}) {
    if (text.trim().isEmpty ||
        text.length > 500000 ||
        !noteKinds.contains(kind)) {
      throw const FormatException();
    }
    _database.execute('INSERT INTO notes(bot,body,kind,at) VALUES(?,?,?,?)', [
      bot,
      text,
      kind,
      DateTime.now().millisecondsSinceEpoch,
    ]);
  }

  void removeNote(String bot, int id) => _transaction(() {
    _database.execute('DELETE FROM notes WHERE bot=? AND id=?', [bot, id]);
    if (_database.updatedRows == 1) setOption('summary/$bot', '');
  });
  void removeMessages(String bot, Set<int> ids) => _transaction(() {
    setOption('summary/$bot', '');
    for (final seq in ids) {
      _database.execute('DELETE FROM messages WHERE bot=? AND seq=?', [
        bot,
        seq,
      ]);
    }
  });
  String exportNotes(String bot) => jsonEncode([
    for (final note in notes(bot).reversed)
      {'kind': note.kind, 'body': note.body},
  ]);
  List<({String kind, String body})> previewNotes(String source) {
    if (source.length > 8000000) throw const FormatException();
    final input = jsonDecode(source);
    if (input is! List || input.length > 1000) throw const FormatException();
    return [
      for (final row in input)
        if (row case {'kind': String kind, 'body': String body}
            when noteKinds.contains(kind) &&
                body.trim().isNotEmpty &&
                body.length <= 500000)
          (kind: kind, body: body)
        else
          throw const FormatException(),
    ];
  }

  void restoreNotes(String bot, List<({String kind, String body})> items) =>
      _transaction(() {
        for (final item in items) {
          keep(bot, item.body, kind: item.kind);
        }
      });
  int level(String id) {
    final counts = _database.select(
      "SELECT (SELECT count(*) FROM messages WHERE sender=1 AND bot=?) AS messages,(SELECT count(*) FROM notes WHERE bot=? AND kind='flow') AS flows",
      [id, id],
    ).single;
    var points =
        (counts['messages'] as int) ~/ 5 + 30 * (counts['flows'] as int);
    var level = 1;
    while (level < 99 && points >= 5 * level) {
      points -= 5 * level;
      level++;
    }
    return level;
  }

  List<Message> history(
    String id, {
    int? before,
    int limit = -1,
    String query = '',
  }) => [
    for (final row in _database.select(
      'SELECT * FROM messages WHERE bot=? AND (? IS NULL OR seq<?) AND instr(lower(body),lower(?))>0 ORDER BY seq DESC LIMIT ?',
      [id, before, before, query, limit],
    ).reversed)
      if (row case {'seq': int seq, 'body': String body, 'sender': int sender}
          when sender == 0 || sender == 1)
        (id: '$seq', sequence: seq, text: body, isUser: sender == 1)
      else
        throw const FormatException('Invalid message'),
  ];

  int get messageCount =>
      _database.select('SELECT COUNT(*) AS n FROM messages').single['n'] as int;
  int get noteCount =>
      _database.select('SELECT COUNT(*) AS n FROM notes').single['n'] as int;
  List<({String bot, int seq, String text})> recentTasks() => [
    for (final row in _database.select(
      'SELECT bot,seq,body FROM messages WHERE task=1 ORDER BY seq DESC LIMIT 40',
    ))
      if (row case {'bot': String id, 'seq': int seq, 'body': String text})
        (bot: id, seq: seq, text: text),
  ];

  List<UsageBucket> usage({bool week = false, DateTime? now}) {
    final current = (now ?? DateTime.now()).toUtc().add(
      const Duration(hours: 8),
    );
    final start =
        DateTime.utc(current.year, current.month, current.day)
            .subtract(Duration(days: week ? 6 : 0, hours: 8))
            .millisecondsSinceEpoch ~/
        1000;
    return [
      for (final row in _database.select(
        '''
        SELECT bot,task,(at-?)/? AS bucket,count(*) AS n FROM messages
        WHERE sender=0 AND at>=? AND at<? GROUP BY bot,task,bucket
      ''',
        [start, week ? 86400 : 14400, start, start + (week ? 7 : 1) * 86400],
      ))
        if (row case {
          'bot': String id,
          'bucket': int bucket,
          'task': final task,
          'n': int n,
        })
          (
            bot: id,
            bucket: bucket,
            task: task == null ? null : task == 1,
            count: n,
          ),
    ];
  }

  void finish(String id, String input, String reply, {bool task = false}) {
    _transaction(() {
      _database.execute(
        'INSERT INTO messages(bot,sender,body,at,task) VALUES(?,1,?,unixepoch(),NULL),(?,0,?,unixepoch(),?)',
        [id, input, id, reply, task ? 1 : 0],
      );
      _database.execute("UPDATE bots SET draft='' WHERE id=? AND draft=?", [
        id,
        input,
      ]);
    });
  }

  String? label(String pin) => switch (_database.select(
    'SELECT name FROM labels WHERE pin=?',
    [pin],
  ).firstOrNull?['name']) {
    String name => name,
    _ => null,
  };
  void rename(String pin, String name) => _database.execute(
    'INSERT OR REPLACE INTO labels VALUES(?,?)',
    [pin, name],
  );
  String remoteDraft(String identity, String id) => switch (_database.select(
    'SELECT body FROM remote WHERE identity=? AND bot=?',
    [identity, id],
  ).firstOrNull?['body']) {
    String body => body,
    _ => '',
  };
  void editRemote(String identity, String id, String text) => _database.execute(
    "INSERT INTO remote(identity,bot,body) VALUES(?,?,?) ON CONFLICT(identity,bot) DO UPDATE SET body=excluded.body",
    [identity, id, text],
  );
  String operation(String identity, String id, String request, String next) {
    final rows = _database.select(
      'SELECT operation FROM remote WHERE identity=? AND bot=? AND request=?',
      [identity, id, request],
    );
    if (rows.firstOrNull?['operation'] case String previous) return previous;
    _database.execute(
      "INSERT INTO remote VALUES(?,?,'',?,?) ON CONFLICT(identity,bot) DO UPDATE SET operation=excluded.operation,request=excluded.request",
      [identity, id, next, request],
    );
    return next;
  }

  void received(String identity, String id, String operation, String? input) =>
      _database.execute(
        "UPDATE remote SET request=NULL,operation=NULL,body=CASE WHEN body=? THEN '' ELSE body END WHERE identity=? AND bot=? AND operation=?",
        [input, identity, id, operation],
      );
  void clearComputer(String pin) {
    _transaction(() {
      _database.execute(
        'DELETE FROM remote WHERE substr(identity,1,length(?)+1)=?',
        [pin, '$pin/'],
      );
      _database.execute('DELETE FROM options WHERE instr(key,?)=1', [
        'read/$pin/',
      ]);
      _database.execute('DELETE FROM labels WHERE pin=?', [pin]);
    });
  }

  void close() => _database.close();
}

typedef Note = ({int id, String kind, String body, int at});
const noteKinds = {'note', 'flow', 'unfinished'};
typedef Target = ({String pin, String grant, String bot, String label});

typedef Handoff = ({
  String operation,
  String origin,
  int? anchor,
  Target target,
  String text,
  Progress? task,
  bool requestedStop,
});

bool isPending(Handoff item) =>
    item.task == null ||
    item.task?.status == 'running' ||
    item.task?.status == 'waiting';

final class HandoffStore {
  HandoffStore(this._database);
  final Database _database;

  void create() => _database.execute('''
    CREATE TABLE handoffs(
      operation TEXT PRIMARY KEY, origin TEXT NOT NULL REFERENCES bots(id),
      pin TEXT NOT NULL, grantId TEXT NOT NULL, bot TEXT NOT NULL, label TEXT NOT NULL,
      body TEXT NOT NULL, progress TEXT, requestedStop INTEGER NOT NULL DEFAULT 0,
      pending INTEGER NOT NULL DEFAULT 1
    );
    CREATE INDEX outstanding ON handoffs(pending);
    CREATE INDEX by_origin ON handoffs(origin);
  ''');

  bool insert(
    String operation,
    String origin,
    Target target,
    String text, {
    int? anchor,
  }) {
    if (anchor != null &&
        _database.select('SELECT seq FROM messages WHERE bot=? AND seq=?', [
          origin,
          anchor,
        ]).isEmpty) {
      return false;
    }
    _database.execute(
      '''
      INSERT INTO handoffs(operation,origin,pin,grantId,bot,label,body,anchor)
      VALUES(?,?,?,?,?,?,?,COALESCE(?, (SELECT MAX(seq) FROM messages WHERE bot=?),0)) ON CONFLICT(operation) DO NOTHING
    ''',
      [
        operation,
        origin,
        target.pin,
        target.grant,
        target.bot,
        target.label,
        text,
        anchor,
        origin,
      ],
    );
    return _database.updatedRows == 1;
  }

  void stopping(String operation) => _database.execute(
    'UPDATE handoffs SET requestedStop=1 WHERE operation=? AND pending=1',
    [operation],
  );

  void save(String operation, Progress task) {
    final data = jsonEncode({
      'id': task.id,
      'title': task.title,
      'status': task.status,
      'step': task.step,
      'stopping': task.stopping,
      'result': task.result,
    });
    _database.execute(
      'UPDATE handoffs SET progress=?,pending=? WHERE operation=? AND pending=1 AND progress IS NOT ?',
      [
        data,
        task.status == 'running' || task.status == 'waiting' ? 1 : 0,
        operation,
        data,
      ],
    );
  }

  List<Handoff> pending() => _database
      .select('SELECT * FROM handoffs WHERE pending=1')
      .map(_read)
      .toList();
  List<Handoff> forBot(String origin) => _database
      .select('SELECT * FROM handoffs WHERE origin=? ORDER BY rowid DESC', [
        origin,
      ])
      .map(_read)
      .toList();

  Handoff _read(Row row) {
    if (row case {
      'operation': String operation,
      'origin': String origin,
      'pin': String pin,
      'grantId': String grant,
      'bot': String bot,
      'label': String label,
      'body': String text,
      'progress': final saved,
      'requestedStop': int stop,
    }) {
      return (
        operation: operation,
        origin: origin,
        anchor: row['anchor'] as int?,
        target: (pin: pin, grant: grant, bot: bot, label: label),
        text: text,
        task: saved is String ? progress(jsonDecode(saved)) : null,
        requestedStop: stop == 1,
      );
    }
    throw const FormatException('Invalid handoff');
  }
}
