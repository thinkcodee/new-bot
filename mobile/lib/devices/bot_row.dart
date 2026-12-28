import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/theme.dart';

class BotRow extends StatelessWidget {
  const BotRow({
    super.key,
    required this.bot,
    required this.thread,
    required this.onOpen,
    this.onManage,
    this.status,
    this.pending = false,
  });
  final Bot bot;
  final Thread thread;
  final VoidCallback onOpen;
  final VoidCallback? onManage;
  final String? status;
  final bool pending;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: thread,
    builder: (context, child) {
      final s = Strings.of(context);
      final preview = thread.draft.isNotEmpty
          ? s.draftPreview(thread.draft)
          : status;
      final avatar = BotAvatar(bot, size: onManage == null ? 46 : 38);
      return Container(
        constraints: BoxConstraints(minHeight: onManage == null ? 64 : 56),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: pending ? Palette.line.resolveFrom(context) : null,
          borderRadius: cardRadius,
        ),
        child: Row(
          children: [
            if (onManage != null)
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: onManage,
                child: Semantics(label: s.moreActions, child: avatar),
              )
            else
              avatar,
            const SizedBox(width: 9),
            Expanded(
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.centerLeft,
                onPressed: onOpen,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bot.label(s),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Font.body.copyWith(
                        fontSize: 17,
                        color: Palette.ink.resolveFrom(context),
                      ),
                    ),
                    if (preview != null)
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Font.preview.copyWith(
                          color: Palette.soft.resolveFrom(context),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (thread.unread > 0)
              Unread(thread.unread)
            else if (onManage != null)
              GestureDetector(
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Icon(
                    CupertinoIcons.chevron_right,
                    size: 14,
                    color: Palette.soft.resolveFrom(context),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class Unread extends StatelessWidget {
  const Unread(this.count, {super.key});
  final int count;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: const BoxDecoration(
      color: Palette.accent,
      borderRadius: pillRadius,
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      semanticsLabel: Strings.of(context).unread(count),
      style: Font.detail.copyWith(color: CupertinoColors.white),
    ),
  );
}
