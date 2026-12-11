import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../services/bridge_service.dart';
import '../../../l10n/app_localizations.dart';

class CodexAccountPicker extends StatefulWidget {
  const CodexAccountPicker({super.key});

  @override
  State<CodexAccountPicker> createState() => _CodexAccountPickerState();
}

class _CodexAccountPickerState extends State<CodexAccountPicker> {
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    final bridge = context.read<BridgeService?>();
    if (bridge == null) return;
    _refresh = Timer.periodic(
      const Duration(minutes: 1),
      (_) => bridge.refreshAccountUsage(),
    );
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bridge = context.watch<BridgeService?>();
    if (bridge == null) return const SizedBox.shrink();
    final accounts = bridge.codexAccounts;
    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        if (accounts.servers.isEmpty) return const SizedBox.shrink();
        return PopupMenuButton<String>(
          key: const ValueKey('codex_account_picker'),
          tooltip: AppLocalizations.of(context).codexAccountQuota,
          initialValue: accounts.selected,
          onOpened: bridge.refreshAccountUsage,
          onSelected: (id) {
            accounts.select(id);
            bridge.refreshAccountUsage();
            bridge.requestUsage();
          },
          itemBuilder: (_) => [
            for (final id in accounts.servers)
              PopupMenuItem(value: id, child: Text(id)),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${accounts.selected} ▾',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Text(
                  accounts.remaining ?? '…',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
