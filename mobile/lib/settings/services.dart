import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/devices/device_menu.dart';
import 'package:new_bot_mobile/pairing/computer_link.dart';
import 'package:new_bot_mobile/settings/device_settings.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/runtime/accounts.dart';
import 'package:new_bot_mobile/runtime/model_page.dart';
import 'package:new_bot_mobile/runtime/online.dart';
import 'package:new_bot_mobile/runtime/phone_runtime.dart';
import 'package:new_bot_mobile/runtime/phone_scope.dart';
import 'package:new_bot_mobile/runtime/phone_settings.dart';
import 'package:new_bot_mobile/settings/account_form.dart';
import 'package:new_bot_mobile/settings/sections.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';
import 'package:new_bot_mobile/theme.dart';

String serviceName(Service service, Strings s) => switch (service) {
  Service.qwen => s.qwen,
  Service.glm => s.glm,
  Service.doubao => s.doubao,
  Service.siliconflow => s.siliconflow,
  Service.custom => s.customApi,
  _ => service.label,
};

class ServiceMark extends StatelessWidget {
  const ServiceMark(this.service, {super.key, this.size = 27});
  final Service service;
  final double size;
  @override
  Widget build(BuildContext context) {
    final symbol = switch (service) {
      Service.siliconflow => CupertinoIcons.layers,
      Service.openrouter => CupertinoIcons.arrow_branch,
      Service.custom => CupertinoIcons.chevron_left_slash_chevron_right,
      _ => null,
    };
    return symbol != null
        ? Icon(symbol, size: size, color: Palette.accent.resolveFrom(context))
        : Image.asset(
            'assets/services/${service.name}.png',
            width: size,
            height: size,
            color: [Service.openai, Service.grok].contains(service)
                ? Palette.ink.resolveFrom(context)
                : null,
          );
  }
}

class Models extends StatelessWidget {
  const Models(this.links, {super.key});
  final List<ComputerLink> links;
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final local = PhoneScope.of(context)!;
    final book = local.models;
    final custom = local.bots
        .where(
          (bot) => book.legacy(bot.id) != null || book.choice(bot.id) != null,
        )
        .length;
    final engine = local.store.engine == LocalEngine.qwen
        ? 'Qwen2.5 0.5B'
        : s.system;
    Future<void> add() async {
      final device = await page<Device>(
        context,
        Providers(local, links: links),
      );
      if (context.mounted && device != null) Navigator.pop(context, device);
    }

    return DetailPage(
      s.modelServices,
      [
        Section(
          [
            Entry(
              s.mainModel,
              icon: CupertinoIcons.cube,
              hint: book.main.offline
                  ? (local.allowed ? engine : s.inactive)
                  : book.main.model,
              open: () => page<void>(context, ModelPage(local, null)),
            ),
            Entry(
              s.perBot,
              hint: custom == 0 ? s.followMain : s.customChoices(custom),
              icon: CupertinoIcons.person_2,
              open: () => page<void>(context, const _BotChoices()),
            ),
            Entry(
              s.webSearch,
              icon: CupertinoIcons.search,
              hint: book.search ? 'DeepSeek' : s.inactive,
              open: () => page<void>(context, const _SearchSettings()),
            ),
          ],
          label: s.useModels,
          inset: 48,
        ),
        Section(
          [
            for (final account in book.accounts)
              Entry(
                account.name,
                leading: ServiceMark(account.service),
                subtitle: accountSummary(account, s),
                open: () => page<void>(context, _AccountPage(local, account)),
              ),
            Entry(
              s.addService,
              leading: Icon(
                CupertinoIcons.plus_circle,
                color: Palette.accent.resolveFrom(context),
              ),
              open: add,
            ),
          ],
          label: s.accountList,
          inset: 53,
        ),
        Caption(s.modelExplain),
        Section([
          Entry(
            s.localModel,
            icon: CupertinoIcons.device_phone_portrait,
            subtitle: engine,
            hint: local.allowed ? s.enabled : s.inactive,
            open: () => page<void>(context, PhoneSettings(runtime: local)),
          ),
        ]),
      ],
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: add,
        child: Icon(CupertinoIcons.plus, semanticLabel: s.addService),
      ),
    );
  }
}

String accountSummary(Account account, Strings s) => [
  s.modelCount(account.models.length),
  if (account.suffix.isNotEmpty) '•••• ${account.suffix}',
].join(' · ');

class _BotChoices extends StatelessWidget {
  const _BotChoices();
  @override
  Widget build(BuildContext context) {
    final local = PhoneScope.of(context)!;
    final s = Strings.of(context);
    String description(String id) {
      final choice = local.models.choice(id);
      return local.models.legacy(id) ??
          (choice == null
              ? s.followMain
              : choice.offline
              ? s.localModel
              : choice.model);
    }

    return DetailPage(s.perBot, [
      Section(
        [
          for (final bot in local.bots)
            Entry(
              bot.label(s),
              leading: BotAvatar(bot, size: 40),
              subtitle: description(bot.id),
              open: () => page<void>(context, ModelPage(local, bot.id)),
            ),
        ],
        label: s.modelPerBot,
        inset: 64,
      ),
      Caption(s.modelExplain),
    ]);
  }
}

class _SearchSettings extends StatelessWidget {
  const _SearchSettings();
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final local = PhoneScope.of(context)!;
    final book = local.models;
    return DetailPage(s.webSearch, [
      Section([
        Entry(
          'DeepSeek',
          leading: const ServiceMark(Service.deepseek),
          trailing: book.deepseek == null
              ? null
              : CupertinoSwitch(value: book.search, onChanged: book.setSearch),
          hint: book.deepseek == null ? s.addAccount : null,
          open: book.deepseek == null
              ? () => page<bool>(context, AccountForm(local, Service.deepseek))
              : null,
        ),
      ]),
      Caption(s.searchServiceHint),
    ]);
  }
}

class Providers extends StatefulWidget {
  const Providers(this.runtime, {super.key, this.links = const []});
  final List<ComputerLink> links;
  final PhoneRuntime runtime;
  @override
  State<Providers> createState() => _ProvidersState();
}

class _ProvidersState extends State<Providers> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final local = widget.runtime;
    final services = Service.values
        .where(
          (item) =>
              item != Service.custom &&
              '${serviceName(item, s)} ${item.name}'.toLowerCase().contains(
                query,
              ),
        )
        .toList();
    final computers = computerServices.keys.join(
      Localizations.localeOf(context).languageCode == 'zh' ? '、' : ', ',
    );
    final mac = '$computers ${s.onComputer}'.toLowerCase().contains(query);
    final useCustom =
        '${s.customApi} custom api chat completions responses messages'
            .toLowerCase()
            .contains(query);
    Future<void> add(Service service) async {
      FocusScope.of(context).unfocus();
      final saved = await page<bool>(context, AccountForm(local, service));
      if (context.mounted && saved == true) Navigator.pop(context);
    }

    return DetailPage(s.addService, [
      CupertinoSearchTextField(
        placeholder: s.providerSearch,
        onChanged: (value) =>
            setState(() => query = value.trim().toLowerCase()),
      ),
      const SizedBox(height: 24),
      if (services.isNotEmpty)
        Section([
          LayoutBuilder(
            builder: (context, box) {
              final scale = MediaQuery.textScalerOf(context).scale(13);
              final columns = (box.maxWidth / (scale * 6.55)).floor().clamp(
                2,
                4,
              );
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Wrap(
                  children: [
                    for (final service in services)
                      SizedBox(
                        width: box.maxWidth / columns,
                        child: Builder(
                          builder: (context) {
                            final account = local.models.accounts
                                .where((a) => a.service == service)
                                .firstOrNull;
                            return CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 2,
                              ),
                              onPressed: () async {
                                if (account == null) return add(service);
                                await page<void>(
                                  context,
                                  _AccountPage(local, account),
                                );
                                if (mounted) setState(() {});
                              },
                              child: Column(
                                children: [
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      ServiceMark(service, size: 31),
                                      if (account != null)
                                        Positioned(
                                          bottom: -5,
                                          right: -8,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Palette.surface
                                                  .resolveFrom(context),
                                            ),
                                            child: Icon(
                                              CupertinoIcons
                                                  .checkmark_circle_fill,
                                              color: Palette.online.resolveFrom(
                                                context,
                                              ),
                                              size: 17,
                                              semanticLabel: s.enabled,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    serviceName(service, s),
                                    style: Font.detail.copyWith(
                                      color: Palette.ink.resolveFrom(context),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ], label: s.onlineServices),
      if (services.isEmpty && !mac && !useCustom) Caption(s.noMatch),
      if (useCustom || services.isEmpty && !mac)
        Section([
          Entry(
            s.customApi,
            leading: const ServiceMark(Service.custom),
            subtitle: Api.values.map((api) => api.label).join(' / '),
            open: () => add(Service.custom),
          ),
        ]),
      if (mac) ...[
        Section([
          Entry(
            computers,
            icon: CupertinoIcons.desktopcomputer,
            open: () async {
              final device = await page<Device>(
                context,
                _ComputerServices(widget.links, local),
              );
              if (context.mounted && device != null) {
                Navigator.pop(context, device);
              }
            },
          ),
        ], label: s.onComputer),
        Caption(s.computerModels),
      ],
    ]);
  }
}

const computerServices = {
  'Ollama': 11434,
  'LM Studio': 1234,
  'Bionic': 1235,
  'oMLX': 8000,
};

class _ComputerServices extends StatelessWidget {
  const _ComputerServices(this.links, this.local);
  final List<ComputerLink> links;
  final PhoneRuntime local;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge(links),
      builder: (context, child) {
        return DetailPage(s.onComputer, [
          Caption(s.computerModels),
          Section([
            for (final entry in computerServices.entries)
              Entry(
                entry.key,
                icon: CupertinoIcons.desktopcomputer,
                subtitle: 'http://localhost:${entry.value}/v1',
              ),
          ]),
          if (links.isNotEmpty)
            Section([
              for (final link in links)
                if (link.computer case final device?)
                  Entry(
                    device.label(s),
                    icon: device.icon,
                    hint: device.status(s),
                    open: () => Navigator.pop(context, device),
                  ),
              Entry(
                s.connectComputer,
                icon: CupertinoIcons.plus_circle,
                open: () async {
                  final device = await page<Device>(
                    context,
                    DeviceSettings(links, local.phone),
                  );
                  if (context.mounted && device != null) {
                    Navigator.pop(context, device);
                  }
                },
              ),
            ], label: s.remoteBots),
        ]);
      },
    );
  }
}

class _AccountPage extends StatefulWidget {
  const _AccountPage(this.local, this.account);
  final PhoneRuntime local;
  final Account account;
  @override
  State<_AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<_AccountPage> {
  Online? connection;
  bool busy = false;
  @override
  void dispose() {
    connection?.cancel();
    super.dispose();
  }

  Future<void> test(String model) async {
    final s = Strings.of(context);
    final account = widget.account;
    if (!await confirm(
          context,
          s.testAccount,
          '$model\n${account.url}\n\n${s.testHint}',
        ) ||
        !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      final provider = await account.open(model);
      if (!mounted) return;
      connection = provider;
      await provider.test();
      if (mounted) await notice(context, s.testOk);
    } on Object {
      if (mounted) await notice(context, s.cloudError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final s = Strings.of(context);
    final book = widget.local.models;
    final model = book.main.account == account.id
        ? book.main.model
        : account.models.first;
    Future<void> assign(String name) async {
      if (!await confirm(
            context,
            s.setMain,
            '$name\n${account.url}\n\n${s.cloudConsent}',
          ) ||
          !context.mounted) {
        return;
      }
      book.select(null, Choice(account.id, name));
      Navigator.pop(context);
    }

    return DetailPage(s.accountInfo, [
      Section([
        Entry(
          account.name,
          leading: ServiceMark(account.service),
          subtitle: accountSummary(account, s),
        ),
        Entry(s.serviceUrl, subtitle: account.url),
        Entry(s.apiProtocol, hint: account.api.label),
        Entry(
          busy ? s.waitingTest : s.testAccount,
          icon: CupertinoIcons.bolt,
          subtitle: model,
          open: busy ? null : () => test(model),
        ),
      ]),
      Section([
        for (final name in account.models.take(5))
          Entry(
            name,
            trailing: book.main.account == account.id && name == book.main.model
                ? const Icon(CupertinoIcons.check_mark)
                : null,
            open: busy ? null : () => assign(name),
          ),
        if (account.models.length > 5)
          Entry(
            s.modelFilter,
            icon: CupertinoIcons.search,
            open: () async {
              final name = await page<String>(
                context,
                ModelList(account.models),
              );
              if (name != null && context.mounted) await assign(name);
            },
          ),
      ], label: s.setMain),
      CupertinoButton(
        onPressed: busy
            ? null
            : () async {
                final saved = await page<bool>(
                  context,
                  AccountForm(widget.local, account.service, editing: account),
                );
                if (context.mounted && saved == true) Navigator.pop(context);
              },
        child: Text(s.editAccount),
      ),
      CupertinoButton(
        onPressed: busy
            ? null
            : () async {
                if (!await confirm(
                      context,
                      s.removeAccount,
                      s.disconnectHint,
                    ) ||
                    !context.mounted) {
                  return;
                }
                try {
                  await book.disconnect(account);
                  if (context.mounted) Navigator.pop(context);
                } on Object {
                  if (context.mounted) await notice(context, s.localError);
                }
              },
        child: Text(
          s.removeAccount,
          style: const TextStyle(color: CupertinoColors.systemRed),
        ),
      ),
    ]);
  }
}
