import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/storage/phone_store.dart';
import 'package:new_bot_mobile/chat/chrome.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/runtime/phone_runtime.dart';
import 'package:new_bot_mobile/pairing/remote_chat.dart';
import 'package:new_bot_mobile/pairing/computer_link.dart';
import 'package:new_bot_mobile/handoff/handoffs.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/devices/device_menu.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/theme.dart';

Future<void> showActivity(
  BuildContext context,
  PhoneRuntime local,
  Handoffs? jobs,
  List<ComputerLink> links,
  List<Device> devices,
  ValueChanged<Bot> open,
) async {
  final strings = Strings.of(context);
  await page<void>(
    context,
    CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(middle: Text(strings.allDevices)),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([local, jobs, ...links]),
          builder: (context, child) => ListView(
            padding: const EdgeInsets.all(14),
            children: [
              for (final bot in local.bots)
                for (final job in jobs?.forBot(bot.id) ?? const <Handoff>[])
                  RowEntry(
                    job.target.label,
                    subtitle: job.task?.result ?? job.text,
                    open: () {
                      open(bot);
                    },
                  ),
              for (final link in links)
                if (link.computer case final device?) ...[
                  Text(device.label(strings), style: Font.name),
                  if (link.session == null) Text(strings.offline),
                  for (final entry in link.names.entries)
                    if (link.session?.threads[entry.key] case final thread?)
                      RowEntry(
                        entry.value,
                        subtitle: [
                          strings.deviceWork(
                            thread.tasks
                                .where(
                                  (task) =>
                                      task.status == 'running' ||
                                      task.status == 'waiting',
                                )
                                .length,
                            thread.questions.length,
                          ),
                          if (thread.tasks.isNotEmpty)
                            thread.tasks.first.result ??
                                thread.tasks.first.title,
                        ].join(' · '),
                        open: () async {
                          final thread = link.openChat(link.bot(entry.key));
                          await page<Device>(
                            context,
                            RemoteChat(
                              link: link,
                              device: device,
                              devices: devices,
                              bot: link.bot(entry.key),
                            ),
                          );
                          thread.close();
                        },
                      ),
                ],
              if (links.every((link) => link.computer == null) &&
                  local.bots.every(
                    (bot) => jobs?.forBot(bot.id).isEmpty ?? true,
                  ))
                Text(strings.noItems),
            ],
          ),
        ),
      ),
    ),
  );
}
