import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:new_bot_mobile/chat/reading.dart';
import 'package:new_bot_mobile/generated/strings.dart';
import 'package:new_bot_mobile/runtime/phone_runtime.dart';
import 'package:new_bot_mobile/runtime/phone_settings.dart';
import 'package:new_bot_mobile/runtime/online.dart';
import 'package:new_bot_mobile/theme.dart';

class ModelPage extends StatefulWidget {
  const ModelPage(this.runtime, this.id, {super.key});
  final PhoneRuntime runtime;
  final String id;
  @override
  State<ModelPage> createState() => _ModelPageState();
}

class _ModelPageState extends State<ModelPage> {
  String address = '', model = '', key = '';
  bool busy = false;
  Online? trial;
  @override
  void dispose() {
    trial?.cancel();
    super.dispose();
  }

  Future<void> change(bool enable) async {
    setState(() => busy = true);
    try {
      if (enable) {
        final provider = trial = Online(
          address.trim(),
          model.trim(),
          key.trim(),
        );
        final result = await provider.reply('Reply OK.').last;
        if (!mounted || result.isEmpty) throw const FormatException();
        await widget.runtime.configure(widget.id, provider);
      } else {
        await widget.runtime.configure(widget.id, null);
      }
      if (mounted) Navigator.pop(context);
    } on Object {
      if (mounted) await notice(context, Strings.of(context).cloudError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final target = widget.runtime.recipient(widget.id);
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(middle: Text(strings.enableModel)),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            CupertinoButton(
              onPressed: () =>
                  page<void>(context, PhoneSettings(runtime: widget.runtime)),
              child: Text(strings.localModel),
            ),
            Text(strings.cloudModel, style: Font.name),
            const SizedBox(height: 10),
            Text(strings.cloudHelp, style: Font.preview),
            if (target != null) ...[
              Text(
                '\n$target\n${widget.runtime.store.option("tokens/${widget.id}") ?? 0} tokens',
              ),
              CupertinoButton(
                onPressed: busy ? null : () => change(false),
                child: Text(strings.revokeModel),
              ),
            ],
            for (final label in [
              strings.endpoint,
              strings.modelName,
              'API Key',
            ])
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: CupertinoTextField(
                  enabled: !busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  padding: const EdgeInsets.all(14),
                  placeholder: label,
                  obscureText: label == 'API Key',
                  onChanged: (value) {
                    if (label == strings.endpoint) {
                      address = value;
                    } else if (label == strings.modelName) {
                      model = value;
                    } else {
                      key = value;
                    }
                  },
                ),
              ),
            CupertinoButton(
              onPressed: busy ? null : () => change(true),
              child: Text(busy ? strings.connecting : strings.testModel),
            ),
          ],
        ),
      ),
    );
  }
}
