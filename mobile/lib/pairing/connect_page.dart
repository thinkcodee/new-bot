import 'package:flutter/services.dart';
import 'package:new_bot_mobile/settings/fields.dart';
import 'package:new_bot_mobile/settings/sections.dart';
import 'package:new_bot_mobile/devices/bot_avatar.dart';
import 'package:new_bot_mobile/devices/device.dart';
import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/pairing/computer_link.dart';
import 'package:new_bot_mobile/pairing/protocol.dart';
import 'package:new_bot_mobile/theme.dart';

extension ProblemLabel on Problem {
  String label(Strings strings) => switch (this) {
    Problem.invalid => strings.invalidInvite,
    Problem.upgrade => strings.upgrade,
    Problem.revoked => strings.revoked,
    Problem.denied => strings.denied,
    Problem.expired => strings.expired,
    Problem.busy => strings.busy,
    Problem.offline => strings.unavailable,
    Problem.identity => strings.identity,
    Problem.duplicate => strings.duplicate,
    Problem.camera => strings.camera,
    Problem.cameraBusy => strings.cameraBusy,
    Problem.permission => strings.permission,
    Problem.storage => strings.storage,
  };
}

class ConnectionStatus extends StatelessWidget {
  const ConnectionStatus(this.link, {super.key});
  final ComputerLink link;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final problem = link.problem;
    final message = switch (problem) {
      Problem.offline => strings.connectionDelayed,
      null when link.computer?.isOnline == true => strings.botUnavailable,
      null => strings.connecting,
      _ => problem.label(strings),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center, style: Font.body),
        if (problem != null && link.canReconnect)
          CupertinoButton(
            onPressed: link.busy ? null : link.reconnect,
            child: Text(strings.retry),
          ),
      ],
    );
  }
}

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.link});
  final ComputerLink link;
  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final input = TextEditingController();
  Invitation? invitation;
  Problem? problem;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void _check(String text) {
    FocusScope.of(context).unfocus();
    try {
      final value = Invitation.parse(text);
      setState(() {
        invitation = value;
        problem = null;
      });
    } on FormatException {
      setState(() => problem = Problem.invalid);
    }
  }

  bool scanning = false;
  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on PlatformException {
      text = null;
    }
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      await _manual(emptyClipboard: true);
      return;
    }
    _check(text);
    if (problem == Problem.invalid) await _manual(invalid: true);
  }

  Future<void> _manual({
    bool emptyClipboard = false,
    bool invalid = false,
  }) async {
    final s = Strings.of(context);
    setState(() => problem = null);
    final result = await showCupertinoModalPopup<Invitation>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          void check() {
            try {
              Navigator.pop(context, Invitation.parse(input.text));
            } on FormatException {
              update(() {
                invalid = true;
                emptyClipboard = false;
              });
            }
          }

          return Padding(
            padding: MediaQuery.viewInsetsOf(context),
            child: Container(
              decoration: BoxDecoration(
                color: Palette.side.resolveFrom(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(s.manualInput, style: Font.name),
                          ),
                          CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: () => Navigator.pop(context),
                            child: Text(s.cancel),
                          ),
                        ],
                      ),
                      Section([
                        Field(
                          s.inviteContent,
                          input,
                          placeholder: s.manual,
                          lines: 5,
                          limit: 128,
                          focus: true,
                          onChange: (_) => update(() {
                            invalid = false;
                            emptyClipboard = false;
                          }),
                          trailing: CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: () async {
                              try {
                                final value = await Clipboard.getData(
                                  Clipboard.kTextPlain,
                                );
                                if (!context.mounted) return;
                                final text = value?.text?.trim() ?? '';
                                update(() {
                                  emptyClipboard = text.isEmpty;
                                  invalid = text.length > 128;
                                  if (!emptyClipboard && !invalid) {
                                    input.text = text;
                                  }
                                });
                              } on PlatformException {
                                if (context.mounted) {
                                  update(() => emptyClipboard = true);
                                }
                              }
                            },
                            child: Text(s.paste, style: Font.preview),
                          ),
                        ),
                      ]),
                      if (invalid || emptyClipboard)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            invalid ? s.invalidInvite : s.invitePasteFailed,
                            style: Font.preview.copyWith(
                              color: CupertinoColors.systemRed.resolveFrom(
                                context,
                              ),
                            ),
                          ),
                        ),
                      Caption(s.pairText),
                      CupertinoButton.filled(
                        onPressed: input.text.trim().isEmpty ? null : check,
                        child: Text(s.checkInvite),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    if (mounted && result != null) setState(() => invitation = result);
  }

  Future<void> _scan() async {
    final strings = Strings.of(context);
    setState(() {
      scanning = true;
      problem = null;
    });
    try {
      final text = await widget.link.scan((
        prompt: strings.pairIntro,
        cancel: strings.cancel,
      ));
      if (mounted && text != null) _check(text);
    } on Problem catch (error) {
      if (mounted) setState(() => problem = error);
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> _confirm(Invitation invite) async {
    final link = widget.link;
    await link.pair(invite);
    if (!mounted) return;
    if (link.computer != null) {
      Navigator.pop(context, link.computer);
      return;
    }
    setState(() {
      problem = link.problem;
      invitation = null;
      input.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return ListenableBuilder(
      listenable: widget.link,
      builder: (context, child) {
        final link = widget.link;
        final code = link.code;
        return PopScope(
          canPop: code == null,
          child: CupertinoPageScaffold(
            backgroundColor: Palette.side.resolveFrom(context),
            navigationBar: CupertinoNavigationBar(
              automaticallyImplyLeading: false,
              middle: Text(strings.connectComputer),
              leading: CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: code == null || widget.link.canCancel
                    ? () async {
                        await widget.link.cancelPair();
                        if (context.mounted) Navigator.pop(context);
                      }
                    : null,
                child: Text(strings.cancel),
              ),
            ),
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  if (code != null) ...[
                    const SizedBox(height: 30),
                    Text(strings.waitForMac, style: Font.body),
                    const SizedBox(height: 22),
                    Section([
                      Padding(
                        padding: const EdgeInsets.all(22),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            code,
                            style: Font.title.copyWith(letterSpacing: 8),
                          ),
                        ),
                      ),
                    ]),
                  ] else if (invitation case final invite?) ...[
                    const _PairArt(),
                    Caption(strings.checkMac),
                    Section([
                      Entry(
                        strings.computerAddress,
                        icon: CupertinoIcons.desktopcomputer,
                        hint: invite.host,
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Caption(strings.fingerprint),
                            Text(
                              invite.pin,
                              style: Font.preview.copyWith(
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]),
                    CupertinoButton.filled(
                      onPressed: link.busy ? null : () => _confirm(invite),
                      child: Text(strings.confirmPair),
                    ),
                    CupertinoButton(
                      onPressed: link.busy
                          ? null
                          : () => setState(() {
                              invitation = null;
                              input.clear();
                            }),
                      child: Text(strings.back),
                    ),
                  ] else ...[
                    const _PairArt(),
                    Text(
                      strings.pairIntro,
                      textAlign: TextAlign.center,
                      style: Font.name.copyWith(fontSize: 20),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 11, 8, 24),
                      child: Text(
                        strings.pairHelp,
                        textAlign: TextAlign.center,
                        style: Font.preview.copyWith(
                          height: 1.65,
                          color: Palette.soft.resolveFrom(context),
                        ),
                      ),
                    ),
                    if (problem case final issue?)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          issue.label(strings),
                          textAlign: TextAlign.center,
                          style: Font.preview.copyWith(
                            color: CupertinoColors.systemRed.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                      )
                    else if (defaultTargetPlatform == TargetPlatform.android)
                      Caption(strings.scanPrivacy),
                    CupertinoButton.filled(
                      onPressed: scanning ? null : _scan,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(CupertinoIcons.qrcode_viewfinder),
                          const SizedBox(width: 8),
                          Flexible(child: Text(strings.scan)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Section(
                      [
                        Entry(
                          strings.pasteInvite,
                          icon: CupertinoIcons.doc_on_clipboard,
                          open: _paste,
                        ),
                        Entry(
                          strings.manualInput,
                          icon: CupertinoIcons.keyboard,
                          open: () => _manual(),
                        ),
                      ],
                      label: strings.otherWays,
                      inset: 48,
                    ),
                    Caption(strings.pairHint),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PairArt extends StatelessWidget {
  const _PairArt();
  @override
  Widget build(BuildContext context) {
    final ink = Palette.ink.resolveFrom(context);
    final surface = Palette.surface.resolveFrom(context);
    final accent = Palette.accent.resolveFrom(context);
    final compact = MediaQuery.sizeOf(context).height < 720;
    return ExcludeSemantics(
      child: Center(
        child: Padding(
          padding: EdgeInsets.only(
            top: compact ? 0 : 16,
            bottom: compact ? 12 : 26,
          ),
          child: SizedBox(
            height: compact ? 94 : 140,
            child: FittedBox(
              child: SizedBox(
                width: 225,
                height: 140,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 174,
                      height: 111,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(width: 6, color: ink),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const BotAvatar(Bot.chief, size: 55),
                          const SizedBox(width: 12),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              CupertinoIcons.qrcode,
                              size: 52,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 9,
                      child: Container(
                        height: 8,
                        width: 210,
                        decoration: BoxDecoration(
                          color: Palette.soft.resolveFrom(context),
                          borderRadius: pillRadius,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      bottom: 5,
                      child: Transform.rotate(
                        angle: .14,
                        child: Container(
                          width: 56,
                          height: 102,
                          decoration: BoxDecoration(
                            color: surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(width: 3, color: ink),
                            boxShadow: menuShadow,
                          ),
                          child: Icon(
                            CupertinoIcons.qrcode_viewfinder,
                            size: 41,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
