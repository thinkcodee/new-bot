import 'package:new_bot_mobile/chat/materials.dart';
import 'package:new_bot_mobile/pairing/task_detail.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/chat/draft_field.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/chat/chrome.dart';
import 'package:new_bot_mobile/chat/panel.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/pairing/workspace.dart';
import 'package:new_bot_mobile/pairing/report.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/pairing/computer_link.dart';
import 'package:new_bot_mobile/pairing/connect_page.dart';
import 'package:new_bot_mobile/pairing/protocol.dart';
import 'package:new_bot_mobile/pairing/session.dart';
import 'package:new_bot_mobile/theme.dart';

class RemoteChat extends StatefulWidget {
  const RemoteChat({
    super.key,
    required this.link,
    required this.bot,
    required this.device,
    required this.devices,
    this.showQuestions = false,
  });
  final ComputerLink link;
  final bool showQuestions;
  final Device device;
  final Bot bot;
  final List<Device> devices;
  @override
  State<RemoteChat> createState() => _RemoteChatState();
}

class _RemoteChatState extends State<RemoteChat> {
  ComputerLink get link => widget.link;
  String get id => widget.bot.id;
  final scroll = ScrollController(keepScrollOffset: false);
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> _send({
    int? quote,
    bool historical = false,
    Question? question,
    String? answer,
  }) {
    if (scroll.hasClients) scroll.jumpTo(0);
    return link.send(
      id,
      quote: quote,
      historical: historical,
      question: question,
      answer: answer,
    );
  }

  Message? quote;
  int? citationGeneration;
  bool failed = false, historical = false;
  late bool expanded = widget.showQuestions;
  void _cite(int seq, String text) => setState(() {
    historical = true;
    citationGeneration = link.generation;
    quote = (
      id: '$seq',
      sequence: seq,
      text: text,
      isUser: false,
      at: null,
      model: null,
    );
  });
  Future<void> _more() async {
    final strings = Strings.of(context);
    final choice = await choose(context, [
      if (can('history')) strings.searchChat,
      if (canReport(link)) strings.report,
      if (canReport(link) && link.can('team') && link.names.length > 1)
        strings.team,
      strings.panel,
    ], title: can('send') ? link.session?.recipient : null);
    if (!mounted || choice == null || !link.names.containsKey(id)) return;
    if (choice == strings.team) {
      final names = {
        for (final row in link.names.entries)
          if (row.key != id)
            '@${row.value} · ${row.key}': Bot(row.key, row.value),
      };
      final bot = names[await choose(context, names.keys)];
      if (!mounted || bot == null) return;
      return report(context, link, bot, origin: id);
    }
    if (choice == strings.report) return report(context, link, widget.bot);
    if (choice == strings.searchChat) {
      return openHistory(context, link, widget.bot, cite: _cite);
    }
    showPanel(context, widget.bot, widget.device, link: link);
  }

  bool can(String permission) =>
      (permission != 'send' || link.session?.recipient != null) &&
      link.session?.permissions.contains(permission) == true;

  Future<void> _perform(Future<void> Function() operation) async {
    if (link.acting) return;
    try {
      await operation();
      if (mounted) {
        setState(() {
          failed = false;
          quote = null;
        });
      }
    } on Exception {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _act(Map<String, Object> action) async {
    if (await link.act({'botId': id, ...action}) is! Accepted) {
      throw Problem.invalid;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final thread = widget.device.thread(widget.bot);
    return ListenableBuilder(
      listenable: link,
      builder: (context, child) {
        final data = link.session?.threads[id];
        final citation = citationGeneration == link.generation ? quote : null;
        final messages = data?.messages ?? const <Message>[];
        final selected =
            citation != null &&
                data != null &&
                (historical && can("history") || messages.contains(citation))
            ? citation
            : null;
        return CupertinoPageScaffold(
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                children: [
                  ChatHeader(
                    data == null ? Bot(id, strings.remoteBots) : link.bot(id),
                    widget.device,
                    widget.devices,
                    isConnecting:
                        link.problem == null && !widget.device.isOnline,
                    pending: data?.questions.length ?? 0,
                    questions: () => setState(() => expanded = !expanded),
                    panel: data == null
                        ? null
                        : () => showPanel(
                            context,
                            widget.bot,
                            widget.device,
                            link: link,
                          ),
                  ),
                  if (expanded && data != null && data.questions.isNotEmpty)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight * .4,
                      ),
                      child: Container(
                        margin: const EdgeInsets.all(10),
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(
                          color: CupertinoColors.black,
                          borderRadius: cardRadius,
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            children: [
                              for (final question in data.questions)
                                _question(question, strings),
                              if (can('history'))
                                CupertinoButton(
                                  onPressed: () => openHistory(
                                    context,
                                    link,
                                    widget.bot,
                                    questions: true,
                                  ),
                                  child: Text(strings.waitingForYou),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: data == null
                        ? Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: ConnectionStatus(link),
                            ),
                          )
                        : ListView(
                            controller: scroll,
                            reverse: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            children: [
                              for (final item
                                  in link.outgoing(id).toList().reversed)
                                Column(
                                  key: ObjectKey(item),
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Bubble(
                                      item.text,
                                      mine: true,
                                      bot: widget.bot,
                                    ),
                                    Text(
                                      item.accepted
                                          ? strings.remoteAccepted
                                          : strings.remoteSending,
                                      style: Font.detail.copyWith(
                                        color: Palette.soft.resolveFrom(
                                          context,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              if (data.reply case final reply?) ...[
                                if (can('stopReply'))
                                  CupertinoButton(
                                    onPressed: () => _stop({
                                      'kind': 'stopReply',
                                      'runId': reply.id,
                                    }),
                                    child: Text(strings.stop),
                                  ),
                                if (reply.text.isEmpty)
                                  Text(strings.localBusy, style: Font.preview)
                                else
                                  Bubble(reply.text, mine: false),
                              ],

                              for (final message in messages.reversed)
                                Bubble(
                                  message.text,
                                  key: ValueKey(message.id),
                                  mine: message.isUser,
                                  bot: widget.bot,
                                  onHold: () async {
                                    final snapshot = link.generation;
                                    final result = await choose(context, [
                                      strings.shareText,
                                      strings.copyText,
                                      if (can('send')) strings.quote,
                                      strings.readFull,
                                    ]);
                                    if (!mounted ||
                                        !link.names.containsKey(id) ||
                                        snapshot != link.generation ||
                                        result == null) {
                                      return;
                                    }
                                    if (result == strings.shareText) {
                                      await share(this.context, message.text);
                                      return;
                                    }
                                    if (result == strings.copyText) {
                                      copyText(message.text);
                                      return;
                                    }
                                    if (result == strings.quote) {
                                      setState(() {
                                        citationGeneration = snapshot;
                                        quote = message;
                                        historical = false;
                                      });
                                      return;
                                    }
                                    await _perform(() async {
                                      final grant = link.session?.grant;
                                      final generation = link.generation;
                                      final text = can('history')
                                          ? (await link.inspect(
                                              id,
                                              'message',
                                              id: '${message.sequence}',
                                            )).items.single.body
                                          : message.text;
                                      if (mounted &&
                                          grant == link.session?.grant) {
                                        await page<void>(
                                          this.context,
                                          Reader(
                                            widget.bot.name,
                                            text,
                                            guard: link,
                                            valid: () =>
                                                link.session?.grant == grant &&
                                                generation == link.generation &&
                                                link.can('read'),
                                          ),
                                        );
                                      }
                                    });
                                  },
                                ),
                              for (final task in data.tasks)
                                TaskProgress(
                                  task: task,
                                  onOpen: can("history")
                                      ? () =>
                                            openTask(context, link, id, task.id)
                                      : null,
                                  onStop: can('stopTask')
                                      ? () => _stop({
                                          'kind': 'stopTask',
                                          'taskId': task.id,
                                        })
                                      : null,
                                ),
                              if (can('history'))
                                CupertinoButton(
                                  onPressed: () => openHistory(
                                    context,
                                    link,
                                    widget.bot,
                                    cite: _cite,
                                  ),
                                  child: Text(strings.loadEarlier),
                                ),
                              Text(
                                can("core")
                                    ? strings.workPermission
                                    : strings.remoteHelp,
                                style: Font.preview,
                              ),
                            ],
                          ),
                  ),
                  if (data != null && link.queued(id).isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${link.waiting(id) ? strings.remoteWaiting : strings.retainDraft} · ${link.queued(id)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Font.preview,
                          ),
                        ),
                        CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: link.acting
                              ? null
                              : () => link.cancelQueue(id),
                          child: Text(
                            link.waiting(id)
                                ? strings.cancelQueue
                                : strings.restore,
                            style: Font.preview,
                          ),
                        ),
                      ],
                    ),
                  if (selected != null)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            selected.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        CupertinoButton(
                          onPressed: () => setState(() => quote = null),
                          child: Text(strings.cancel),
                        ),
                      ],
                    ),
                  if (data != null && can('send'))
                    ConstrainedBox(
                      constraints: DraftField.constraintsFor(constraints),
                      child: DraftField(
                        leading: CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: _more,
                          child: Icon(
                            CupertinoIcons.plus_circle,
                            semanticLabel: strings.moreActions,
                          ),
                        ),
                        status: failed ? strings.remoteFailure : null,
                        thread: thread,
                        botName: widget.bot.name,
                        onChanged: (text) {
                          try {
                            link.edit(id, text);
                          } on Exception {
                            setState(() => failed = true);
                          }
                        },
                        actions: [
                          CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: link.acting
                                ? null
                                : data.reply != null && selected == null
                                ? () => _perform(() async {
                                    final draft = thread.draft;
                                    if (link.queued(id).isNotEmpty &&
                                        !link.waiting(id)) {
                                      throw Problem.busy;
                                    }
                                    if (await confirm(
                                          context,
                                          strings.queueDraft,
                                          [
                                            link.session?.recipient ?? '',
                                            draft,
                                          ].join('\n'),
                                        ) &&
                                        mounted &&
                                        thread.draft == draft) {
                                      link.enqueue(id);
                                    }
                                  })
                                : () => _perform(
                                    () => _send(
                                      quote: selected?.sequence,
                                      historical:
                                          selected != null && historical,
                                    ),
                                  ),
                            child: Icon(
                              CupertinoIcons.arrow_up_circle_fill,
                              size: 32,
                              semanticLabel: strings.generate,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (data != null || failed)
                    ConstrainedBox(
                      constraints: DraftField.constraintsFor(constraints),
                      child: SingleChildScrollView(
                        child: Text(
                          failed ? strings.remoteFailure : strings.remoteRead,
                          style: Font.preview,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _question(Question question, Strings strings) => Column(
    children: [
      Text(
        question.text,
        style: Font.name.copyWith(color: CupertinoColors.white),
      ),
      if (can('decide'))
        Wrap(
          children: [
            if (can('send'))
              for (final answer in question.answers)
                CupertinoButton(
                  onPressed: () =>
                      _perform(() => _send(question: question, answer: answer)),
                  child: Text(
                    answer,
                    style: const TextStyle(color: CupertinoColors.white),
                  ),
                ),
            CupertinoButton(
              onPressed: () => _perform(
                () => _act({
                  'kind': 'ignore',
                  'seq': question.seq,
                  'at': question.at,
                }),
              ),
              child: Text(strings.ignore),
            ),
          ],
        ),
    ],
  );

  Future<void> _stop(Map<String, Object> action) async {
    if (await confirmStop(context) && mounted) {
      await _perform(() => _act(action));
    }
  }
}
