import 'package:new_bot_mobile/devices/navigation.dart';
import 'package:new_bot_mobile/settings/settings_page.dart';
import 'package:new_bot_mobile/devices/activity.dart';
import 'package:new_bot_mobile/devices/bot_row.dart';
import 'package:new_bot_mobile/chat/chrome.dart';
import 'package:new_bot_mobile/chat/materials.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/chat/local_actions.dart';
import 'package:new_bot_mobile/devices/home_bots.dart';
import 'package:new_bot_mobile/devices/groups.dart';
import 'package:new_bot_mobile/settings/services.dart';
import 'package:new_bot_mobile/pairing/workspace.dart';

import 'package:new_bot_mobile/handoff/handoffs.dart';
import 'package:new_bot_mobile/runtime/phone_scope.dart';
import 'package:new_bot_mobile/runtime/phone_settings.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/chat/chat_page.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/devices/device_menu.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/pairing/computer_link.dart';
import 'package:new_bot_mobile/pairing/connect_page.dart';
import 'package:new_bot_mobile/pairing/shared_bots.dart';
import 'package:new_bot_mobile/theme.dart';

class BotList extends StatefulWidget {
  const BotList({
    super.key,
    this.computers = const [],
    this.action,
    this.links = const [],
    this.handoffs,
  });

  final List<Device> computers;
  final Widget? action;
  final List<ComputerLink> links;
  final Handoffs? handoffs;

  @override
  State<BotList> createState() => _BotListState();
}

class _BotListState extends State<BotList> {
  late Device phone;
  bool ownsPhone = false;
  bool initialized = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final local = PhoneScope.of(context);
    if (local != null) {
      if (!initialized) {
        previous = local.store.option('device');
        initialized = true;
        inbox.setMethodCallHandler((call) async {
          if (mounted) await incomingMaterial(context, local);
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) incomingMaterial(context, local);
        });
      }
      phone = local.phone;
    } else if (!ownsPhone) {
      phone = Device.phone();
      ownsPhone = true;
    }
  }

  List<Device> get devices => [phone, ...widget.computers];
  late Device current = phone;

  @override
  void didUpdateWidget(BotList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!devices.contains(current)) current = phone;
    for (final device in widget.computers) {
      if (device.id == previous) {
        current = device;
        previous = null;
      }
    }
  }

  Future<void> _connect(ComputerLink link) async {
    final selected = await Navigator.of(context).push(
      CupertinoPageRoute<Device>(builder: (context) => ConnectPage(link: link)),
    );
    if (mounted && selected != null) _select(selected);
  }

  @override
  void dispose() {
    if (initialized) inbox.setMethodCallHandler(null);
    if (ownsPhone) phone.dispose();
    super.dispose();
  }

  Future<void> _open(Bot bot, {Device? from}) async {
    final device = from ?? current;
    final thread = device.thread(bot)..open();
    final route = _ChatRoute(
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      builder: (context) => ChatPage(
        handoffs: widget.handoffs,
        devices: devices,
        device: device,
        bot: bot,
        action: widget.action,
      ),
    );
    final selected = await Navigator.of(context).push(route);
    if (!mounted) return;
    thread.close();
    if (selected != null) _select(selected);
  }

  String? query;
  final collapsed = <String>{'archive'};
  String? previous;
  void _select(Device device) {
    previous = null;
    PhoneScope.of(context)?.store.setOption('device', device.id);
    setState(() {
      current = device;
      tab = HomeTab.bots;
      query = null;
    });
  }

  HomeTab tab = HomeTab.bots;
  void _changeTab(HomeTab target) {
    FocusScope.of(context).unfocus();
    setState(() {
      tab = target;
      query = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final local = PhoneScope.of(context);
    final next = widget.links
        .where((item) => item.computer == null)
        .firstOrNull;
    final selected = widget.links
        .where((item) => item.computer == current)
        .firstOrNull;
    final ink = Palette.ink.resolveFrom(context);
    late final bots = current.isLocal ? local?.bots ?? Bot.values : Bot.values;
    final term = query?.trim().toLowerCase() ?? '';
    Future<void> plus() async {
      final choice = local == null
          ? strings.connectComputer
          : next == null && widget.links.isEmpty
          ? strings.createBot
          : await choose(context, [
              strings.createBot,
              strings.newGroup,
              strings.managePins,
              strings.addService,
              if (next != null) strings.connectComputer,
            ]);
      if (!context.mounted) return;
      if (choice == strings.connectComputer && next != null) {
        await _connect(next);
        return;
      }
      if (local == null) return;
      if (choice == strings.newGroup) {
        _select(phone);
        await nameGroup(context, local);
      } else if (choice == strings.managePins) {
        _select(phone);
        await page<void>(context, ManagePins(local));
      } else if (choice == strings.addService) {
        final next = await page<Device>(
          context,
          Providers(local, links: widget.links),
        );
        if (mounted && next != null) _select(next);
      } else if (choice == strings.createBot) {
        _select(phone);
        await page<void>(context, EditBot(runtime: local));
      }
      if (!context.mounted) return;
    }

    Widget list() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 9),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          Text(
                            strings.appName,
                            style: Font.title.copyWith(fontSize: 22),
                          ),
                          const SizedBox(width: 12),
                          DeviceMenu(
                            devices: devices,
                            current: current,
                            onChanged: _select,
                            activity: local == null
                                ? null
                                : () => _changeTab(HomeTab.activity),
                            connect: next == null || next.needsUnlock
                                ? null
                                : () => _connect(next),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Palette.surface.resolveFrom(context),
                                borderRadius: pillRadius,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(current.icon, size: 15, color: ink),
                                  const SizedBox(width: 4),
                                  Text(
                                    current.label(strings),
                                    style: Font.preview.copyWith(color: ink),
                                  ),
                                  Icon(
                                    CupertinoIcons.chevron_down,
                                    size: 12,
                                    color: ink,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                ?widget.action,
                if (local != null)
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () =>
                        setState(() => query = query == null ? '' : null),
                    child: Icon(
                      query == null
                          ? CupertinoIcons.search
                          : CupertinoIcons.xmark,
                      color: ink,
                      size: 22,
                      semanticLabel: strings.search,
                    ),
                  ),
                if (next case final link? when link.needsUnlock)
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: link.busy ? null : link.restore,
                    child: Text(strings.retry),
                  )
                else if (next != null || local != null)
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: plus,
                    child: Icon(
                      CupertinoIcons.plus,
                      color: ink,
                      semanticLabel: local == null
                          ? strings.connectComputer
                          : widget.links.isEmpty
                          ? strings.createBot
                          : strings.moreActions,
                    ),
                  ),
              ],
            ),
          ),
          if (next?.needsUnlock == true)
            Text(strings.storage, style: Font.preview),
          if (query != null)
            CupertinoSearchTextField(
              autofocus: true,
              placeholder: strings.search,
              onChanged: (value) => setState(() => query = value),
            ),
          Expanded(
            child: selected != null && term.isEmpty
                ? SharedBots(
                    link: selected,
                    devices: devices,
                    onChanged: _select,
                  )
                : local != null && term.isEmpty && current.isLocal
                ? HomeBots(local, _open, collapsed)
                : ListView(
                    key: PageStorageKey(current.id),
                    padding: const EdgeInsets.only(top: 8),
                    children: [
                      if (selected != null) ...[
                        for (final entry in selected.names.entries)
                          if (selected.can('read'))
                            RowEntry(
                              entry.value,
                              subtitle: selected
                                  .session
                                  ?.threads[entry.key]
                                  ?.messages
                                  .where(
                                    (row) =>
                                        row.text.toLowerCase().contains(term),
                                  )
                                  .firstOrNull
                                  ?.text,
                              open: () => openHistory(
                                context,
                                selected,
                                Bot(entry.key, entry.value),
                                initial: term,
                              ),
                            ),
                      ] else if (term.isNotEmpty && local != null) ...[
                        for (final bot in bots) ...[
                          if (bot.label(strings).toLowerCase().contains(term))
                            RowEntry(
                              bot.label(strings),
                              open: () => _open(bot),
                            ),
                          for (final note in local.store.notes(
                            bot.id,
                            query: term,
                          ))
                            RowEntry(
                              note.body,
                              subtitle:
                                  '${bot.label(strings)} · ${strings.library}',
                              open: () => openNote(context, local, bot, note),
                            ),
                          for (final message
                              in local.store
                                  .history(bot.id, query: term)
                                  .reversed)
                            RowEntry(
                              message.text,
                              subtitle:
                                  '${bot.label(strings)} · #${message.sequence}',
                              open: () => page<void>(
                                context,
                                Reader(
                                  bot.label(strings),
                                  message.text,
                                  actions: [
                                    CupertinoButton(
                                      onPressed: () => localActions(
                                        context,
                                        local,
                                        bot,
                                        widget.handoffs,
                                        content: message.text,
                                      ),
                                      child: Text(strings.moreActions),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ] else ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 6, 18, 10),
                          child: Text(
                            strings.bots,
                            style: Font.preview.copyWith(
                              color: Palette.soft.resolveFrom(context),
                            ),
                          ),
                        ),
                        for (final bot in bots)
                          BotRow(
                            bot: bot,
                            thread: current.thread(bot),
                            onOpen: () => _open(bot),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
    if (local == null) {
      return CupertinoPageScaffold(child: SafeArea(child: list()));
    }
    final pending = widget.computers.fold(
      0,
      (sum, device) => sum + device.decisions,
    );
    return ActivityAlerts(
      local: local,
      links: widget.links,
      jobs: widget.handoffs,
      child: CupertinoPageScaffold(
        backgroundColor: Palette.side.resolveFrom(context),
        child: Column(
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: switch (tab) {
                  HomeTab.bots => list(),
                  HomeTab.activity => Activity(
                    jobs: widget.handoffs,
                    links: widget.links,
                    devices: devices,
                    openLocal: (bot) => _open(bot, from: phone),
                    select: _select,
                  ),
                  HomeTab.settings => SettingsPage(
                    links: widget.links,
                    current: current,
                    select: _select,
                  ),
                },
              ),
            ),
            Navigation(selected: tab, pending: pending, onChange: _changeTab),
          ],
        ),
      ),
    );
  }
}

class _ChatRoute extends CupertinoPageRoute<Device> {
  _ChatRoute({required this.reduceMotion, required super.builder});
  final bool reduceMotion;

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) =>
      !reduceMotion && super.canTransitionFrom(previousRoute);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!reduceMotion) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return super.buildTransitions(
      context,
      kAlwaysCompleteAnimation,
      kAlwaysDismissedAnimation,
      FadeTransition(opacity: animation, child: child),
    );
  }
}
