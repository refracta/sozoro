import 'dart:async';

import 'package:ccpocket/features/codex_session/widgets/codex_voice_button.dart';
import 'package:ccpocket/l10n/app_localizations.dart';
import 'package:ccpocket/l10n/app_localizations_delegates.dart';
import 'package:ccpocket/services/bridge_service.dart';
import 'package:ccpocket/services/voice_call_slot.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'call controls stay accessible across routes and leave input usable',
    (tester) async {
      final bridge = BridgeService();
      addTearDown(bridge.dispose);
      bridge.codexAccounts.announce(['codex1'], true);

      const channel = MethodChannel('FlutterWebRTC.Method');
      final messenger = tester.binding.defaultBinaryMessenger;
      final mic = Completer<Object?>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getUserMedia') return mic.future;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        RepositoryProvider.value(
          value: bridge,
          child: MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (_, child) => CodexVoiceHost(child: child!),
            routes: {
              '/': (context) => Scaffold(
                body: Column(
                  children: [
                    const CodexVoiceButton(sessionId: 'chat'),
                    TextButton(
                      onPressed: () => Navigator.pushNamed(context, '/other'),
                      child: const Text('Other chat'),
                    ),
                  ],
                ),
              ),
              '/other': (_) => const Scaffold(body: TextField()),
            },
          ),
        ),
      );
      final routeBarriers = find.byType(ModalBarrier).evaluate().length;
      final bot = Object();
      expect(VoiceCallSlot.acquire(bot), isTrue);
      await tester.pump();
      final callButton = find.byKey(const ValueKey('codex_voice_call'));
      expect(tester.widget<IconButton>(callButton).onPressed, isNull);
      VoiceCallSlot.release(bot);
      await tester.pump();
      await tester.tap(callButton);
      await tester.pump();
      expect(find.byKey(const ValueKey('codex_voice_end')), findsOneWidget);
      expect(VoiceCallSlot.acquire(bot), isFalse);
      expect(find.byType(ModalBarrier), findsNWidgets(routeBarriers));
      await tester.tap(find.text('Other chat'));
      await tester.pumpAndSettle();
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey('codex_voice_end')))
            .label,
        'End call',
      );
      await tester.enterText(find.byType(TextField), 'kept draft');
      await tester.tap(find.byKey(const ValueKey('codex_voice_end')));
      await tester.pump();
      expect(find.text('kept draft'), findsOneWidget);
      expect(find.byKey(const ValueKey('codex_voice_end')), findsNothing);
      expect(VoiceCallSlot.owner.value, isNull);
      mic.completeError(PlatformException(code: 'cancelled'));
      await tester.pump();
    },
  );
}
