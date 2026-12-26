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
  });
  final Bot bot;
  final Thread thread;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: thread,
    builder: (context, child) {
      final strings = Strings.of(context);
      final preview = thread.draft.isNotEmpty
          ? strings.draftPreview(thread.draft)
          : null;
      return CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: onOpen,
        child: Row(
          children: [
            BotAvatar(bot, size: 44),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 61),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: Palette.line.resolveFrom(context),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bot.label(strings),
                            style: Font.name.copyWith(
                              color: Palette.ink.resolveFrom(context),
                            ),
                          ),
                          if (preview != null) ...[
                            const SizedBox(height: 5),
                            Text(
                              preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Font.preview.copyWith(
                                color: Palette.soft.resolveFrom(context),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (thread.unread > 0)
                      Container(
                        margin: const EdgeInsets.only(left: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Palette.accent.resolveFrom(context),
                          borderRadius: pillRadius,
                        ),
                        child: Text(
                          '${thread.unread}',
                          semanticsLabel: strings.unread(thread.unread),
                          style: Font.detail.copyWith(
                            color: Palette.surface.resolveFrom(context),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
