import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/devices/device_menu.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/theme.dart';

class ChatHeader extends StatelessWidget {
  const ChatHeader(
    this.bot,
    this.device,
    this.devices, {
    super.key,
    this.panel,
    this.isConnecting = false,
    this.pending = 0,
    this.questions,
    this.action,
  });
  final Bot bot;
  final Device device;
  final List<Device> devices;
  final VoidCallback? panel, questions;
  final bool isConnecting;
  final int pending;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final ink = Palette.ink.resolveFrom(context);
    return ListenableBuilder(
      listenable: device,
      builder: (context, child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => Navigator.pop(context),
              child: Icon(
                CupertinoIcons.chevron_back,
                color: ink,
                semanticLabel: strings.back,
              ),
            ),
            Expanded(
              child: DeviceMenu(
                devices: devices,
                current: device,
                onChanged: (selected) => Navigator.pop(context, selected),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        BotAvatar(bot, size: 28),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            bot.label(strings),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Font.name.copyWith(color: ink),
                          ),
                        ),
                        if (bot.level case final level?)
                          Padding(
                            padding: const EdgeInsets.only(left: 5),
                            child: Text(
                              'Lv.$level',
                              style: Font.detail.copyWith(
                                color: Palette.soft.resolveFrom(context),
                              ),
                            ),
                          ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            device.isLocal || device.isOnline || isConnecting
                                ? device.label(strings)
                                : '${device.label(strings)} · ${strings.offline}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Font.detail.copyWith(
                              color: Palette.soft.resolveFrom(context),
                            ),
                          ),
                        ),
                        const Icon(CupertinoIcons.chevron_down, size: 11),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (pending > 0)
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: questions,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Palette.accent.resolveFrom(context),
                    borderRadius: pillRadius,
                  ),
                  child: Text(
                    '$pending',
                    style: Font.detail.copyWith(color: CupertinoColors.white),
                  ),
                ),
              ),
            if (panel != null)
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: panel,
                child: Icon(
                  CupertinoIcons.sidebar_right,
                  color: ink,
                  semanticLabel: strings.panel,
                ),
              )
            else
              action ?? const SizedBox(width: 44),
          ],
        ),
      ),
    );
  }
}

class RowEntry extends StatelessWidget {
  const RowEntry(
    this.title, {
    super.key,
    this.subtitle,
    this.open,
    this.icon,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final VoidCallback? open;
  final IconData? icon;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => CupertinoButton(
    padding: EdgeInsets.zero,
    onPressed: open,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      decoration: BoxDecoration(
        color: Palette.surface.resolveFrom(context),
        borderRadius: BorderRadius.circular(13),
      ),
      margin: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: Palette.soft.resolveFrom(context)),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Font.body.copyWith(
                    color: Palette.ink.resolveFrom(context),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Font.detail.copyWith(
                      color: Palette.soft.resolveFrom(context),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (open != null)
            Icon(
              CupertinoIcons.chevron_forward,
              color: Palette.soft.resolveFrom(context),
              size: 14,
            ),
        ],
      ),
    ),
  );
}
