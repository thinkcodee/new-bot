import 'package:new_bot_mobile/handoff/handoff_page.dart';
import 'package:new_bot_mobile/handoff/handoffs.dart';
import 'package:new_bot_mobile/runtime/phone_scope.dart';
import 'package:new_bot_mobile/chat/chrome.dart';
import 'package:new_bot_mobile/chat/local_actions.dart';
import 'package:new_bot_mobile/chat/materials.dart';
import 'package:new_bot_mobile/chat/panel.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/runtime/model_page.dart';
import 'package:new_bot_mobile/runtime/phone_runtime.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';
import 'package:new_bot_mobile/chat/local_composer.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/chat/draft_field.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/devices/device.dart';

import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/theme.dart';

class ChatPage extends StatelessWidget {
  const ChatPage({
    super.key,
    required this.devices,
    required this.device,
    required this.bot,
    required this.action,
    this.handoffs,
  });

  final List<Device> devices;
  final Device device;
  final Bot bot;
  final Widget? action;
  final Handoffs? handoffs;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final local = device.isLocal ? PhoneScope.of(context) : null;
    final bot =
        local?.bots.where((item) => item.id == this.bot.id).firstOrNull ??
        this.bot;
    final thread = device.thread(bot);
    final partial = local?.active == bot.id ? local?.partial ?? '' : '';
    return CupertinoPageScaffold(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => ListenableBuilder(
            listenable: Listenable.merge([thread, handoffs]),
            child: _header(context, bot, local),
            builder: (context, header) {
              final jobs = device.isLocal ? handoffs?.forBot(bot.id) : null;
              final empty =
                  thread.history.isEmpty &&
                  local?.active != bot.id &&
                  partial.isEmpty &&
                  (jobs == null || jobs.isEmpty);
              final notice = local == null
                  ? null
                  : LocalComposer.notice(local, bot, strings);
              return Column(
                children: [
                  ?header,
                  Container(
                    height: 1,
                    color: Palette.line.resolveFrom(context),
                  ),
                  Expanded(
                    child: empty
                        ? notice == null
                              ? _EmptyChat(bot: bot, local: local)
                              : Center(child: DraftNotice(notice))
                        : _History(
                            thread: thread,
                            partial: partial,
                            bot: bot,
                            local: local,
                            service: handoffs,
                            jobs: jobs ?? const [],
                          ),
                  ),
                  if (local != null) ...[
                    DraftImage(local, bot.id),
                    if (local.recipient(bot.id) case final recipient?)
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        onPressed: () =>
                            page<void>(context, ModelPage(local, bot.id)),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                recipient,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Font.detail,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(CupertinoIcons.chevron_down, size: 12),
                          ],
                        ),
                      )
                    else if (!local.allowed && !empty)
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () =>
                            page<void>(context, ModelPage(local, bot.id)),
                        child: Text(strings.enableModel, style: Font.preview),
                      ),
                  ],
                  ConstrainedBox(
                    constraints: DraftField.constraintsFor(constraints),
                    child: local != null
                        ? LocalComposer(
                            runtime: local,
                            more: () =>
                                localActions(context, local, bot, handoffs),
                            bot: bot,
                            status: empty ? null : notice,
                          )
                        : DraftField(
                            thread: thread,
                            botName: bot.label(strings),
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, Bot current, PhoneRuntime? local) {
    return ChatHeader(
      current,
      device,
      devices,
      action: action,
      panel: local == null
          ? null
          : () => showPanel(
              context,
              current,
              device,
              local: local,
              jobs: handoffs,
            ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.bot, this.local});
  final PhoneRuntime? local;
  final Bot bot;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 18),
      child: Column(
        children: [
          BotAvatar(bot, size: 80),
          const SizedBox(height: 16),
          Text(
            local == null
                ? Strings.of(context).draftHelp
                : Strings.of(context).localIntro,
            textAlign: TextAlign.center,
            style: Font.preview.copyWith(
              color: Palette.soft.resolveFrom(context),
            ),
          ),
          if (local case final runtime?)
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                CupertinoButton(
                  onPressed: () =>
                      page<void>(context, ModelPage(runtime, bot.id)),
                  child: Text(Strings.of(context).enableModel),
                ),
                CupertinoButton(
                  onPressed: () => retain(
                    context,
                    runtime,
                    bot.id,
                    runtime.phone.thread(bot).draft,
                  ),
                  child: Text(Strings.of(context).keepText),
                ),
                if (runtime.phone.thread(bot).draft.isEmpty)
                  CupertinoButton(
                    onPressed: () => appendDraft(
                      runtime,
                      bot.id,
                      Strings.of(context).sampleText,
                    ),
                    child: Text(Strings.of(context).sample),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

class _History extends StatefulWidget {
  const _History({
    required this.thread,
    required this.partial,
    required this.local,
    required this.bot,
    required this.service,
    required this.jobs,
  });
  final PhoneRuntime? local;
  final Bot bot;
  final Handoffs? service;
  final List<Handoff> jobs;
  final String partial;
  final Thread thread;

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  late final scroll = ScrollController(
    initialScrollOffset: widget.thread.scrollOffset,
    keepScrollOffset: false,
  )..addListener(_rememberOffset);

  void _rememberOffset() {
    if (!scroll.position.outOfRange) widget.thread.scrollOffset = scroll.offset;
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  final selected = <int>{};
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final local = widget.local;
    final bot = widget.bot;
    final thread = widget.thread;
    final jobs = widget.jobs;
    final service = widget.service;
    final messages = thread.history;
    final rows = <Object>[];
    if (local != null &&
        messages.length >= 60 &&
        local.store
            .history(bot.id, before: messages.first.sequence, limit: 1)
            .isNotEmpty) {
      rows.add(
        CupertinoButton(
          onPressed: () => local.refresh(bot.id, earlier: true),
          child: Text(strings.loadEarlier),
        ),
      );
    }
    if (jobs.any((job) => job.anchor == null)) {
      rows.add(Text(strings.olderJobs, style: Font.preview));
    }
    final remaining = jobs.reversed.toList()
      ..sort(
        (left, right) => (left.anchor ?? -1).compareTo(right.anchor ?? -1),
      );
    for (final message in messages) {
      while (remaining.isNotEmpty &&
          (remaining.first.anchor ?? 0) < message.sequence) {
        rows.add(remaining.removeAt(0));
      }
      rows.add(message);
    }
    rows.addAll(remaining);
    if (local?.active == bot.id) {
      rows.add(Bubble(local!.sending, mine: true, bot: bot));
    }
    if (widget.partial.isNotEmpty) {
      rows.add(Bubble(widget.partial, mine: false));
    }
    void toggle(int seq) => setState(() {
      if (!selected.remove(seq)) selected.add(seq);
    });
    final selection = messages
        .where((row) => selected.contains(row.sequence))
        .map((row) => row.text)
        .join('\n\n');
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: scroll,
            reverse: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[rows.length - index - 1];
              if (row is Widget) return row;
              if (row is Handoff && service != null) {
                return HandoffCard(
                  key: ValueKey(row.operation),
                  service: service,
                  item: row,
                );
              }
              final message = row as Message;
              return Bubble(
                message.text,
                key: ValueKey(message.id),
                mine: message.isUser,
                bot: bot,
                selected: selected.contains(message.sequence),
                onHold: local == null
                    ? null
                    : () {
                        if (selected.isNotEmpty) {
                          toggle(message.sequence);
                          return;
                        }
                        localActions(
                          context,
                          local,
                          bot,
                          service,
                          content: message.text,
                          anchor: message.sequence,
                          select: () => toggle(message.sequence),
                        );
                      },
              );
            },
          ),
        ),
        if (selected.isNotEmpty && local != null)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                CupertinoButton(
                  onPressed: () => setState(selected.clear),
                  child: Text(strings.cancel),
                ),
                CupertinoButton(
                  onPressed: () => localActions(
                    context,
                    local,
                    bot,
                    service,
                    content: selection,
                    anchor: messages
                        .where((row) => selected.contains(row.sequence))
                        .lastOrNull
                        ?.sequence,
                  ),
                  child: Text('${strings.moreActions} (${selected.length})'),
                ),
                CupertinoButton(
                  onPressed: () async {
                    if (await confirm(
                          context,
                          strings.removeItem,
                          strings.confirmRemove,
                        ) &&
                        mounted) {
                      local.store.removeMessages(bot.id, selected);
                      local.refresh(bot.id);
                      setState(selected.clear);
                    }
                  },
                  child: Text(strings.removeItem),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
