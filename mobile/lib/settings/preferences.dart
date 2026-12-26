import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/runtime/model_page.dart';
import 'package:new_bot_mobile/runtime/phone_runtime.dart';
import 'package:new_bot_mobile/runtime/phone_scope.dart';
import 'package:new_bot_mobile/runtime/phone_settings.dart';
import 'package:new_bot_mobile/settings/sections.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';

Map<String, String> themes(Strings s) => {
  'light': s.light,
  'dark': s.dark,
  'system': s.system,
};
Map<String, String> languages(Strings s) => {
  'system': s.system,
  'zh': s.chinese,
  'en': s.english,
};

void savePreference(BuildContext context, VoidCallback save) {
  try {
    save();
  } on Exception {
    notice(context, Strings.of(context).localError);
  }
}

class General extends StatelessWidget {
  const General({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final local = PhoneScope.of(context)!;
    Widget choice(
      String key,
      String label,
      Map<String, String> options,
      String fallback,
    ) {
      final selected = local.store.option(key);
      return Options(
        options,
        options.containsKey(selected) ? selected! : fallback,
        (option) => savePreference(context, () => local.change(key, option)),
        label: label,
      );
    }

    return DetailPage(s.general, [
      Section([
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                children: [
                  const BotAvatar(Bot.secretary, size: 30),
                  const SizedBox(width: 6),
                  Expanded(child: Bubble(s.sampleReply, mine: false)),
                ],
              ),
              Bubble(s.sampleAsk, mine: true, bot: Bot.secretary),
            ],
          ),
        ),
      ]),
      choice('theme', s.theme, themes(s), 'system'),
      choice('fontSize', s.fontSize, {
        'small': s.small,
        'normal': s.normal,
        'large': s.large,
        'extraLarge': s.extraLarge,
      }, 'normal'),
      choice('bubble', s.bubbleColor, {
        'mono': s.monochrome,
        'bot': s.botColor,
      }, 'mono'),
      Options(
        languages(s),
        local.store.language ?? 'system',
        (option) => savePreference(
          context,
          () => local.language(option == 'system' ? null : option),
        ),
        label: s.language,
      ),
      Caption(s.timeZone),
    ]);
  }
}

enum Alert {
  question,
  task,
  sound;

  bool enabled(PhoneRuntime local) =>
      switch (local.store.option('alert/$name')) {
        'on' => true,
        'off' => false,
        _ => this != sound,
      };
  void set(PhoneRuntime local, bool value) =>
      local.change('alert/$name', value ? 'on' : 'off');
}

class Alerts extends StatelessWidget {
  const Alerts({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final local = PhoneScope.of(context)!;
    Widget toggle(Alert alert, String label) => Entry(
      label,
      trailing: CupertinoSwitch(
        value: alert.enabled(local),
        onChanged: (value) =>
            savePreference(context, () => alert.set(local, value)),
      ),
    );
    return DetailPage(s.notifications, [
      Section([
        toggle(Alert.question, s.waitingForYou),
        toggle(Alert.task, s.finishAlerts),
      ]),
      Section([toggle(Alert.sound, s.sound)]),
      Caption(s.foregroundHint),
    ]);
  }
}

class Models extends StatelessWidget {
  const Models({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final local = PhoneScope.of(context)!;
    return DetailPage(s.modelServices, [
      Section([
        Entry(
          s.localModel,
          icon: CupertinoIcons.device_phone_portrait,
          subtitle: local.store.engine == LocalEngine.qwen
              ? 'Qwen2.5 0.5B'
              : s.system,
          hint: local.allowed ? s.enabled : s.inactive,
          open: () => page<void>(context, PhoneSettings(runtime: local)),
        ),
      ], label: s.phone),
      Section(
        [
          for (final bot in local.bots)
            Entry(
              bot.label(s),
              leading: BotAvatar(bot, size: 32),
              subtitle:
                  local.recipient(bot.id) ??
                  (local.allowed ? s.localModel : s.inactive),
              open: () => page<void>(context, ModelPage(local, bot.id)),
            ),
        ],
        label: s.modelPerBot,
        inset: 58,
      ),
      Caption(s.modelExplain),
    ]);
  }
}
