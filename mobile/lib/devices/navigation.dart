import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/handoff/handoffs.dart';
import 'package:new_bot_mobile/pairing/computer_link.dart';
import 'package:new_bot_mobile/runtime/phone_runtime.dart';
import 'package:new_bot_mobile/settings/preferences.dart';
import 'package:new_bot_mobile/theme.dart';

enum HomeTab { bots, activity, settings }

class Navigation extends StatelessWidget {
  const Navigation({
    super.key,
    required this.selected,
    required this.pending,
    required this.onChange,
  });
  final HomeTab selected;
  final int pending;
  final ValueChanged<HomeTab> onChange;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final surface = Palette.surface.resolveFrom(context);
    Widget tab(HomeTab value, IconData icon, String title) {
      final active = value == selected;
      final color = (active ? Palette.accent : Palette.soft).resolveFrom(
        context,
      );
      return Expanded(
        child: Semantics(
          selected: active,
          child: CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 6),
            onPressed: () => onChange(value),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 58,
                  height: 27,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      Icon(icon, size: 24, color: color),
                      if (pending > 0 && value == HomeTab.activity)
                        Positioned(
                          top: -4,
                          left: 35,
                          child: Container(
                            alignment: Alignment.center,
                            constraints: const BoxConstraints(
                              minWidth: 20,
                              minHeight: 20,
                            ),
                            decoration: BoxDecoration(
                              color: Palette.accent.resolveFrom(context),
                              border: Border.all(width: 2, color: surface),
                              borderRadius: pillRadius,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              '$pending',
                              textScaler: TextScaler.noScaling,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: CupertinoColors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    style: Font.detail.copyWith(
                      fontSize: 12,
                      color: color,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        border: Border(
          top: BorderSide(
            color: Palette.line.resolveFrom(context),
            width: 1 / MediaQuery.devicePixelRatioOf(context),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            tab(HomeTab.bots, CupertinoIcons.person_2, 'Bot'),
            tab(HomeTab.activity, CupertinoIcons.waveform_path_ecg, s.recent),
            tab(HomeTab.settings, CupertinoIcons.gear_alt, s.settings),
          ],
        ),
      ),
    );
  }
}

class ActivityAlerts extends StatefulWidget {
  const ActivityAlerts({
    super.key,
    required this.local,
    required this.links,
    required this.jobs,
    required this.child,
  });
  final PhoneRuntime local;
  final List<ComputerLink> links;
  final Handoffs? jobs;
  final Widget child;
  @override
  State<ActivityAlerts> createState() => _ActivityAlertsState();
}

class _ActivityAlertsState extends State<ActivityAlerts> {
  final previous =
      <
        ComputerLink,
        ({
          String grant,
          Set<(String, int)> questions,
          Set<(String, String)> active,
        })
      >{};
  Set<String>? handoffs;
  String? activeBot;
  OverlayEntry? banner;
  Timer? timer;
  late final events = Listenable.merge([
    widget.local,
    widget.jobs,
    ...widget.links,
  ]);
  @override
  void initState() {
    super.initState();
    events.addListener(_check);
    _check();
  }

  void _clear() {
    timer?.cancel();
    banner?.remove();
    banner?.dispose();
    banner = null;
  }

  @override
  void dispose() {
    events.removeListener(_check);
    _clear();
    super.dispose();
  }

  void _check() {
    final local = widget.local;
    var newQuestion = false;
    var ended =
        activeBot != null && local.active == null && local.failure == null;
    if (activeBot != local.active) {
      activeBot = local.shortTask ? local.active : null;
    }
    for (final link in widget.links) {
      final session = link.session;
      if (session == null) {
        previous.remove(link);
        continue;
      }
      final old = previous[link];
      final questions = <(String, int)>{}, active = <(String, String)>{};
      for (final row in session.threads.entries) {
        for (final question in row.value.questions) {
          questions.add((row.key, question.seq));
        }
        for (final task in row.value.tasks) {
          final key = (row.key, task.id);
          if (task.status == 'waiting' || task.status == 'running') {
            active.add(key);
          } else if (old != null &&
              old.grant == session.grant &&
              old.active.contains(key)) {
            ended = true;
          }
        }
      }
      if (old != null &&
          old.grant == session.grant &&
          questions.difference(old.questions).isNotEmpty) {
        newQuestion = true;
      }
      previous[link] = (
        grant: session.grant,
        questions: questions,
        active: active,
      );
    }
    if (widget.jobs != null && local.active == null) {
      final pending = local.store.handoffs
          .pending()
          .map((job) => job.operation)
          .toSet();
      if (handoffs?.difference(pending).isNotEmpty == true) ended = true;
      handoffs = pending;
    }
    if (!mounted ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final question = newQuestion && Alert.question.enabled(local);
    if (!question && !(ended && Alert.task.enabled(local))) return;
    _clear();
    if (Alert.sound.enabled(local)) {
      unawaited(SystemSound.play(SystemSoundType.alert));
    }
    banner = OverlayEntry(
      builder: (context) {
        final s = Strings.of(context);
        return Positioned(
          top: 0,
          left: 14,
          right: 14,
          child: SafeArea(
            bottom: false,
            child: Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Palette.surface.resolveFrom(context),
                  borderRadius: cardRadius,
                  boxShadow: menuShadow,
                ),
                child: CupertinoButton(
                  padding: const EdgeInsets.all(12),
                  onPressed: _clear,
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.bell, size: 19),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          question ? s.actionNeeded : s.taskEnded,
                          style: Font.preview.copyWith(
                            color: Palette.ink.resolveFrom(context),
                          ),
                        ),
                      ),
                      Icon(
                        CupertinoIcons.xmark,
                        size: 16,
                        semanticLabel: s.done,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    Overlay.of(context).insert(banner!);
    timer = Timer(const Duration(seconds: 4), _clear);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
