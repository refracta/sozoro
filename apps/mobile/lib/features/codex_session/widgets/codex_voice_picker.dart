import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../../services/bridge_service.dart';

Future<void> showCodexVoicePicker(
  BuildContext context,
  BridgeService bridge,
  String sessionId,
) {
  final language = Localizations.localeOf(context).toLanguageTag();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.8,
      child: _VoicePicker(
        bridge: bridge,
        sessionId: sessionId,
        language: language,
      ),
    ),
  );
}

class _VoicePicker extends StatefulWidget {
  final BridgeService bridge;
  final String sessionId;
  final String language;
  const _VoicePicker({
    required this.bridge,
    required this.sessionId,
    required this.language,
  });
  @override
  State<_VoicePicker> createState() => _VoicePickerState();
}

class _VoicePickerState extends State<_VoicePicker> {
  late Future<Map<String, dynamic>> settings;
  String? saving;
  String? saveError;

  @override
  void initState() {
    super.initState();
    settings = load();
  }

  Future<Map<String, dynamic>> load() =>
      widget.bridge.codexVoiceSettings(widget.sessionId, widget.language);

  Future<void> select(String voice, String? selected) async {
    if (saving != null) return;
    if (voice == selected) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = voice;
      saveError = null;
    });
    try {
      await widget.bridge.codexVoiceSettings(
        widget.sessionId,
        widget.language,
        voice: voice,
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true)
        Navigator.pop(context);
    } catch (error) {
      if (mounted)
        setState(() {
          saving = null;
          saveError = error.toString();
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(
              l10n.codexVoiceChoose,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            subtitle: Text(l10n.codexVoiceNextCall),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              tooltip: MaterialLocalizations.of(context).closeButtonLabel,
              onPressed: () => Navigator.pop(context),
            ),
          ),
          if (saveError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(saveError!),
            ),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: settings,
              builder: (context, result) {
                if (result.connectionState != ConnectionState.done)
                  return const Center(child: CircularProgressIndicator());
                if (result.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          result.error.toString(),
                          textAlign: TextAlign.center,
                        ),
                        TextButton(
                          onPressed: () => setState(() => settings = load()),
                          child: Text(l10n.retry),
                        ),
                      ],
                    ),
                  );
                }
                final data = result.requireData;
                final options = (data['voices'] as List)
                    .whereType<Map<String, dynamic>>()
                    .toList();
                if (options.isEmpty)
                  return Center(child: Text(l10n.codexVoiceEmpty));
                final selected = data['selected'] as String?;
                return ListView.builder(
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final option = options[index];
                    final voice = option['voice'] as String;
                    final detail = [option['accent'], option['description']]
                        .whereType<String>()
                        .where((value) => value.trim().isNotEmpty)
                        .join(' · ');
                    return ListTile(
                      selected: voice == selected,
                      title: Text(option['name'] as String),
                      subtitle: detail.isEmpty ? null : Text(detail),
                      trailing: saving == voice
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : voice == selected
                          ? const Icon(Icons.check)
                          : null,
                      onTap: saving == null
                          ? () => select(voice, selected)
                          : null,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
