import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/devices/device_menu.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/handoff/handoffs.dart';
import 'package:new_bot_mobile/pairing/computer_link.dart';
import 'package:new_bot_mobile/pairing/shared_bots.dart';
import 'package:new_bot_mobile/pairing/task_detail.dart';
import 'package:new_bot_mobile/runtime/phone_scope.dart';
import 'package:new_bot_mobile/settings/sections.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';
import 'package:new_bot_mobile/theme.dart';

enum _Filter { all, decisions, tasks }

class Activity extends StatefulWidget {
  const Activity({
    super.key,
    required this.jobs,
    required this.links,
    required this.devices,
    required this.openLocal,
    required this.select,
  });
  final Handoffs? jobs;
  final List<ComputerLink> links;
  final List<Device> devices;
  final ValueChanged<Bot> openLocal;
  final ValueChanged<Device> select;
  @override
  State<Activity> createState() => _ActivityState();
}

class _ActivityState extends State<Activity> {
  _Filter filter = _Filter.all;
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final local = PhoneScope.of(context)!;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.jobs, ...widget.links]),
      builder: (context, _) {
        final decisions = <Widget>[],
            running = <Widget>[],
            finished = <Widget>[];
        final bots = {for (final b in local.bots) b.id: b};
        final received = <(String, String, String, String)>{};
        Widget row(Bot bot, String title, String detail, VoidCallback open) =>
            Entry(
              title,
              leading: BotAvatar(bot, size: 34),
              subtitle: detail,
              open: open,
            );
        if (local.active case final id?) {
          final bot = bots[id];
          if (bot != null) {
            running.add(
              row(
                bot,
                local.sending,
                '${s.phone} · ${bot.label(s)} · ${s.remoteRunning}',
                () => widget.openLocal(bot),
              ),
            );
          }
        }
        for (final bot in bots.values) {
          for (final job in widget.jobs?.forBot(bot.id) ?? const <Handoff>[]) {
            final task = job.task;
            if (task != null) {
              received.add((
                job.target.pin,
                job.target.grant,
                job.target.bot,
                task.id,
              ));
            }
            final status = task == null
                ? s.handoffCheck
                : progressLabel(s, task);
            (isPending(job) ? running : finished).add(
              row(
                bot,
                job.text,
                '$status · ${job.target.label}',
                () => widget.openLocal(bot),
              ),
            );
          }
        }
        for (final link in widget.links) {
          final device = link.computer, session = link.session;
          if (device == null || session == null || !link.can('read')) continue;
          for (final item in session.threads.entries) {
            final bot = link.bot(item.key);
            final source = '${device.label(s)} · ${bot.label(s)}';
            void chat({bool questions = false}) => openRemoteChat(
              context,
              link,
              widget.devices,
              widget.select,
              bot.id,
              questions: questions,
            );
            final thread = item.value;
            if (thread.questions.isNotEmpty) {
              decisions.add(
                row(
                  bot,
                  thread.questions.first.text,
                  source,
                  () => chat(questions: true),
                ),
              );
            }
            for (final task in thread.tasks) {
              if (received.contains((
                device.id,
                session.grant,
                bot.id,
                task.id,
              ))) {
                continue;
              }
              final active =
                  task.status == 'waiting' || task.status == 'running';
              (active ? running : finished).add(
                row(bot, task.title, '${progressLabel(s, task)} · $source', () {
                  if (link.session?.grant != session.grant) return;
                  if (link.can('history')) {
                    openTask(context, link, bot.id, task.id);
                  } else {
                    chat();
                  }
                }),
              );
            }
          }
        }
        for (final task in local.store.recentTasks()) {
          final bot = bots[task.bot];
          if (bot != null) {
            finished.add(
              row(
                bot,
                task.text,
                '${s.remoteDone} · ${s.phone} · ${bot.label(s)}',
                () => page<void>(context, Reader(bot.label(s), task.text)),
              ),
            );
          }
        }
        final visible = [
          if (filter != _Filter.tasks && decisions.isNotEmpty)
            Section(
              decisions,
              label: filter == _Filter.all ? s.waitingForYou : null,
              inset: 60,
            ),
          if (filter != _Filter.decisions) ...[
            if (running.isNotEmpty) Section(running, inset: 60),
            if (finished.isNotEmpty) Section(finished, inset: 60),
          ],
        ];
        return Column(
          children: [
            PageTitle(s.recent),
            Expanded(
              child: ListView(
                key: const PageStorageKey('activity'),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                children: [
                  Options(
                    {
                      _Filter.all: s.all,
                      _Filter.decisions: s.waitingForYou,
                      _Filter.tasks: s.tasks,
                    },
                    filter,
                    (value) => setState(() => filter = value),
                  ),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 52,
                        horizontal: 18,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            CupertinoIcons.waveform_path_ecg,
                            size: 36,
                            color: Palette.soft.resolveFrom(context),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            switch (filter) {
                              _Filter.all => s.noActivity,
                              _Filter.decisions => s.noQuestions,
                              _Filter.tasks => s.noTasks,
                            },
                            style: Font.name,
                            textAlign: TextAlign.center,
                          ),
                          if (filter == _Filter.all) ...[
                            const SizedBox(height: 10),
                            Text(
                              s.activityHint,
                              style: Font.preview.copyWith(
                                color: Palette.soft.resolveFrom(context),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ...visible,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
