import 'package:new_bot_mobile/settings/fields.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/theme.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/runtime/phone_scope.dart';

Future<T?> page<T>(BuildContext context, Widget child) =>
    Navigator.of(context).push(CupertinoPageRoute<T>(builder: (_) => child));

Widget _guarded(
  BuildContext context,
  Listenable? guard,
  bool Function()? valid,
  Widget child,
) {
  if (guard == null || valid == null) return child;
  return ListenableBuilder(
    listenable: guard,
    builder: (context, _) => valid()
        ? child
        : CupertinoAlertDialog(
            content: Text(Strings.of(context).offline),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(context),
                child: Text(Strings.of(context).done),
              ),
            ],
          ),
  );
}

Future<String?> choose(
  BuildContext context,
  Iterable<String> choices, {
  String? title,
  String? destructive,
  Listenable? guard,
  bool Function()? valid,
}) => showCupertinoModalPopup<String>(
  context: context,
  builder: (context) => _guarded(
    context,
    guard,
    valid,
    CupertinoActionSheet(
      title: title == null ? null : Text(title),
      actions: [
        for (final label in choices)
          CupertinoActionSheetAction(
            isDestructiveAction: label == destructive,
            onPressed: () => Navigator.pop(context, label),
            child: Text(label),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(context),
        child: Text(Strings.of(context).cancel),
      ),
    ),
  ),
);

Future<bool> confirm(
  BuildContext context,
  String title,
  String message, {
  Widget? preview,
  bool destructive = false,
  Listenable? guard,
  bool Function()? valid,
}) async {
  final strings = Strings.of(context);
  return await showCupertinoDialog<bool>(
        context: context,
        builder: (context) => _guarded(
          context,
          guard,
          valid,
          CupertinoAlertDialog(
            title: Text(title),
            content: Column(children: [?preview, Text(message)]),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(context),
                child: Text(strings.cancel),
              ),
              CupertinoDialogAction(
                isDestructiveAction: destructive,
                onPressed: () => Navigator.pop(context, true),
                child: Text(title),
              ),
            ],
          ),
        ),
      ) ??
      false;
}

Future<void> notice(BuildContext context, String text) =>
    showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        content: Text(text),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: Text(Strings.of(context).done),
          ),
        ],
      ),
    );

Future<String?> revise(
  BuildContext context,
  String title,
  String value, {
  String? help,
  String? action,
  Listenable? guard,
  bool Function()? valid,
}) => page<String>(
  context,
  _guarded(context, guard, valid, _Revision(title, value, help, action)),
);

class _Revision extends StatefulWidget {
  const _Revision(this.title, this.input, this.help, this.action);
  final String title, input;
  final String? help, action;
  @override
  State<_Revision> createState() => _RevisionState();
}

class _RevisionState extends State<_Revision> {
  late final text = TextEditingController(text: widget.input);
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: CupertinoNavigationBar(
      middle: Text(widget.title),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => Navigator.pop(context, text.text),
        child: Text(widget.action ?? Strings.of(context).save),
      ),
    ),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (widget.help case final help?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(help, style: Font.preview),
              ),
            Expanded(
              child: CupertinoTextField(
                decoration: fieldSurface(context),
                controller: text,
                expands: true,
                minLines: null,
                maxLines: null,
                textAlignVertical: TextAlignVertical.top,
                padding: const EdgeInsets.all(14),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void copyText(String text) => Clipboard.setData(ClipboardData(text: text));

String messageTime(Strings strings, int seconds, {DateTime? now}) {
  const offset = Duration(hours: 8);
  final sent = DateTime.fromMillisecondsSinceEpoch(
    seconds * 1000,
    isUtc: true,
  ).add(offset);
  final today = (now ?? DateTime.now()).toUtc().add(offset);
  String two(int value) => value.toString().padLeft(2, '0');
  final date = DateTime.utc(sent.year, sent.month, sent.day);
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(date).inDays;
  final day = switch (days) {
    0 => strings.today,
    1 => strings.yesterday,
    _ => [
      if (today.year != sent.year) sent.year,
      two(sent.month),
      two(sent.day),
    ].join('/'),
  };
  return '$day ${two(sent.hour)}:${two(sent.minute)}';
}

class Bubble extends StatelessWidget {
  const Bubble(
    this.text, {
    super.key,
    required this.mine,
    this.onHold,
    this.onTap,
    this.at,
    this.model,
    this.selected = false,
    this.bot,
  });
  final String text;
  final Bot? bot;
  final bool mine, selected;
  final VoidCallback? onHold, onTap;
  final int? at;
  final String? model;
  @override
  Widget build(BuildContext context) {
    final colored =
        mine && bot != null && PhoneScope.of(context)?.useBotColor == true;
    final background = colored
        ? bot!.tint(CupertinoTheme.brightnessOf(context))
        : (mine ? Palette.ink : Palette.bubble).resolveFrom(context);
    final details = [
      if (at case final seconds?) messageTime(Strings.of(context), seconds),
      if (model case final name? when !mine && name.isNotEmpty) name,
    ].join(' · ');
    return GestureDetector(
      onLongPress: onHold,
      onTap: onTap,
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .83,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  border: selected
                      ? Border.all(
                          color: Palette.accent.resolveFrom(context),
                          width: 2,
                        )
                      : null,
                  borderRadius: cardRadius,
                  color: background,
                ),
                child: mine
                    ? Text(
                        text,
                        style: Font.body.copyWith(
                          color: background.computeLuminance() > .18
                              ? CupertinoColors.black
                              : CupertinoColors.white,
                        ),
                      )
                    : Reading(text),
              ),
              if (details.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
                  child: Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Font.detail.copyWith(
                      fontSize: 12,
                      color: Palette.soft.resolveFrom(context),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class Reading extends StatelessWidget {
  const Reading(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    if (!RegExp(r'[#*`>|_\[\]\n]').hasMatch(text) || text.length > 60000) {
      return Text(text, style: Font.body);
    }
    final nodes = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    ).parseLines(text.split('\n'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final node in nodes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: _block(context, node),
          ),
      ],
    );
  }

  Widget _block(BuildContext context, md.Node node) {
    if (node is! md.Element) return Text(node.textContent);
    if (node.tag == 'pre' || node.tag == 'table') {
      final code = node.tag == 'pre';
      final data = code
          ? node.textContent
          : node.children!
                .expand(
                  (item) => item is md.Element
                      ? item.children ?? <md.Node>[]
                      : <md.Node>[],
                )
                .whereType<md.Element>()
                .map(
                  (row) => row.children!
                      .map((cell) => cell.textContent)
                      .join('   │   '),
                )
                .join('\n');
      return Container(
        decoration: BoxDecoration(
          color: Palette.surface.resolveFrom(context),
          borderRadius: BorderRadius.circular(9),
        ),
        padding: const EdgeInsets.only(left: 10),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  data,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                ),
              ),
            ),
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => copyText(data),
              child: Icon(
                CupertinoIcons.doc_on_doc,
                size: 17,
                semanticLabel: Strings.of(context).copyText,
              ),
            ),
          ],
        ),
      );
    }
    return Text.rich(_span(node), style: Font.body);
  }

  TextSpan _span(md.Node node) {
    if (node is! md.Element) return TextSpan(text: node.textContent);
    final children = node.children ?? [];
    return TextSpan(
      style: switch (node.tag) {
        'strong' || 'th' => const TextStyle(fontWeight: FontWeight.w700),
        'h1' ||
        'h2' ||
        'h3' ||
        'h4' => const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        'blockquote' || 'em' => const TextStyle(fontStyle: FontStyle.italic),
        'code' => const TextStyle(fontFamily: 'monospace'),
        _ => null,
      },
      children: [
        if (node.tag == 'blockquote') const TextSpan(text: '│ '),
        if (node.tag == 'img') TextSpan(text: node.attributes['alt'] ?? ''),
        for (final (index, child) in children.indexed) ...[
          if (node.tag == 'ul' || node.tag == 'ol')
            TextSpan(
              text:
                  (index == 0 ? '' : '\n') +
                  (node.tag == 'ol' ? '${index + 1}. ' : '• '),
            ),
          _span(child),
        ],
        if (node.tag == 'a' &&
            [
              'https',
              'http',
            ].contains(Uri.tryParse(node.attributes['href'] ?? '')?.scheme))
          TextSpan(text: ' (${node.attributes['href']})'),
      ],
    );
  }
}

class Reader extends StatelessWidget {
  const Reader(
    this.title,
    this.text, {
    super.key,
    this.actions = const [],
    this.plain = false,
    this.guard,
    this.valid,
  });
  final String title, text;
  final bool plain;
  final List<Widget> actions;
  final Listenable? guard;
  final bool Function()? valid;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([guard]),
    builder: (context, child) {
      final strings = Strings.of(context);
      if (valid?.call() == false) {
        return CupertinoPageScaffold(
          navigationBar: const CupertinoNavigationBar(),
          child: Center(child: Text(strings.offline)),
        );
      }
      return CupertinoPageScaffold(
        navigationBar: CupertinoNavigationBar(
          middle: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: () => copyText(text),
            child: Text(strings.copyText),
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    plain ? Text(text, style: Font.body) : Reading(text),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .25,
                ),
                child: SingleChildScrollView(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      CupertinoButton(
                        onPressed: () => revise(
                          context,
                          strings.selectText,
                          text,
                          action: strings.done,
                          guard: guard,
                          valid: valid,
                        ),
                        child: Text(strings.selectText),
                      ),
                      ...actions,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
