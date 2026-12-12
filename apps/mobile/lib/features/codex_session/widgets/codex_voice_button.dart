import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

import '../../../services/bridge_service.dart';
import '../../../services/android_voice_call.dart';
import '../../../services/voice_call_slot.dart';
import '../../../l10n/app_localizations.dart';

class CodexVoiceButton extends StatelessWidget {
  final String sessionId;
  const CodexVoiceButton({super.key, required this.sessionId});

  @override
  Widget build(BuildContext context) {
    final bridge = context.read<BridgeService?>();
    if (bridge == null) return const SizedBox.shrink();
    final host = context.findAncestorStateOfType<_CodexVoiceHostState>();
    return ListenableBuilder(
      listenable: bridge.codexAccounts,
      builder: (context, _) {
        if (!bridge.codexAccounts.voice || host == null) {
          return const SizedBox.shrink();
        }
        return ListenableBuilder(
          listenable: Listenable.merge([host.call, VoiceCallSlot.owner]),
          builder: (context, _) => IconButton(
            key: const ValueKey('codex_voice_call'),
            icon: Icon(
              host.call.value == null
                  ? Icons.phone_in_talk_outlined
                  : Icons.call_end,
            ),
            tooltip: host.call.value == null
                ? AppLocalizations.of(context).codexVoiceTalk
                : AppLocalizations.of(context).codexVoiceEnd,
            onPressed: host.call.value != null
                ? host.dismiss
                : VoiceCallSlot.owner.value == null
                ? () => host.start(bridge, sessionId)
                : null,
          ),
        );
      },
    );
  }
}

/// Owns the call above the router so changing screens keeps the audio alive.
class CodexVoiceHost extends StatefulWidget {
  final Widget child;
  const CodexVoiceHost({super.key, required this.child});

  @override
  State<CodexVoiceHost> createState() => _CodexVoiceHostState();
}

class _CodexVoiceHostState extends State<CodexVoiceHost>
    with WidgetsBindingObserver {
  final call = ValueNotifier<_VoiceCall?>(null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AndroidVoiceCall.onHangUp((id) {
      if (call.value?._id == id) dismiss();
    });
  }

  void start(BridgeService bridge, String sessionId) {
    if (call.value?.active == true) return;
    final next = _VoiceCall(bridge, sessionId, AppLocalizations.of(context));
    if (!VoiceCallSlot.acquire(next)) return;
    call.value = next;
    next.connect();
  }

  void dismiss() {
    call.value?.finish();
    call.value = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached ||
        (state == AppLifecycleState.paused &&
            AndroidVoiceCall.activeId.value == null)) {
      call.value?.finish('Call ended.');
    }
  }

  @override
  void dispose() {
    AndroidVoiceCall.onHangUp(null);
    WidgetsBinding.instance.removeObserver(this);
    dismiss();
    call.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<_VoiceCall?>(
    valueListenable: call,
    child: widget.child,
    builder: (context, current, child) => ListenableBuilder(
      listenable: current ?? call,
      child: child,
      builder: (context, child) {
        final showBar =
            current != null &&
            (!current.systemStatusVisible || !current.active);
        return Column(
          // Paint the call controls after the navigator: a route's modal barrier
          // excludes earlier siblings from the Android accessibility tree.
          verticalDirection: VerticalDirection.up,
          children: [
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: showBar,
                child: child!,
              ),
            ),
            if (showBar)
              Material(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: SafeArea(
                  bottom: false,
                  child: ListenableBuilder(
                    listenable: current,
                    builder: (context, _) {
                      final l10n = AppLocalizations.of(context);
                      final status = switch (current.status) {
                        'Connecting…' => l10n.codexVoiceConnecting,
                        'Talk to Codex' => l10n.codexVoiceActive,
                        'Call ended.' => l10n.codexVoiceEnded,
                        'Voice disconnected.' => l10n.codexVoiceLost,
                        'Voice connection timed out.' => l10n.codexVoiceTimeout,
                        _ => current.status,
                      };
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Icon(
                              current.active ? Icons.mic : Icons.mic_off,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                status,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            TextButton(
                              key: const ValueKey('codex_voice_end'),
                              onPressed: dismiss,
                              child: Text(
                                current.active
                                    ? l10n.codexVoiceEnd
                                    : MaterialLocalizations.of(context)
                                          .closeButtonLabel,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _VoiceCall extends ChangeNotifier {
  final BridgeService bridge;
  final String sessionId;
  final AppLocalizations l10n;
  _VoiceCall(this.bridge, this.sessionId, this.l10n);
  bool systemStatusVisible = false;

  final _id = const Uuid().v4();
  StreamSubscription<Map<String, dynamic>>? _events;
  RTCPeerConnection? _peer;
  MediaStream? _mic;
  Timer? _timeout;
  bool active = true;
  bool sent = false;
  String status = 'Connecting…';

  void connect() {
    _events = bridge.codexVoiceEvents.listen(_onEvent);
    _timeout = Timer(
      const Duration(seconds: 45),
      () => finish('Voice connection timed out.'),
    );
    unawaited(_start());
  }

  Map<String, dynamic> _message(String type) => {
    'type': type,
    'sessionId': sessionId,
    'callId': _id,
  };

  Future<void> _start() async {
    try {
      if (AndroidVoiceCall.supported) {
        await AndroidVoiceCall.requestNotificationPermission();
        if (!active) return;
      }
      final mic = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true},
        'video': false,
      });
      if (!active) {
        await _releaseMic(mic);
        return;
      }
      _mic = mic;
      if (AndroidVoiceCall.supported) {
        systemStatusVisible = await AndroidVoiceCall.start(_id, l10n);
        if (!active) {
          AndroidVoiceCall.stop(_id);
          return;
        }
        AndroidVoiceCall.activeId.value = _id;
        notifyListeners();
      }
      final peer = await createPeerConnection({
        'sdpSemantics': 'unified-plan',
        'iceServers': <dynamic>[],
      });
      if (!active) {
        await peer.close();
        await peer.dispose();
        return;
      }
      _peer = peer;
      peer.onConnectionState = (state) {
        if (!active) return;
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _timeout?.cancel();
          status = 'Talk to Codex';
          AndroidVoiceCall.connected(_id);
          notifyListeners();
        }
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed ||
            state ==
                RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          finish('Voice disconnected.');
        }
      };
      for (final track in mic.getAudioTracks()) {
        await peer.addTrack(track, mic);
      }
      await peer.createDataChannel('oai-events', RTCDataChannelInit());
      final gathered = Completer<void>();
      peer.onIceGatheringState = (state) {
        if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
            !gathered.isCompleted)
          gathered.complete();
      };
      final offer = await peer.createOffer();
      await peer.setLocalDescription(offer);
      await gathered.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () {},
      );
      final sdp = (await peer.getLocalDescription())?.sdp;
      if (!active) return;
      if (sdp == null) throw StateError('Missing voice connection offer.');
      sent = bridge.sendCodexLive({
        ..._message('codex_voice_start'),
        'sdp': sdp,
      });
      if (!sent) finish('Bridge disconnected.');
    } catch (e) {
      finish(e.toString());
    }
  }

  Future<void> _onEvent(Map<String, dynamic> msg) async {
    if (!active) return;
    if (msg['event'] == 'disconnected') {
      finish('Bridge disconnected.');
      return;
    }
    if (msg['callId'] != _id || msg['sessionId'] != sessionId) return;
    try {
      switch (msg['event']) {
        case 'sdp':
          await _peer?.setRemoteDescription(
            RTCSessionDescription(msg['value'] as String, 'answer'),
          );
        case 'closed':
          finish('Call ended.');
        case 'error':
          finish(msg['value']?.toString() ?? 'Voice unavailable.');
      }
    } catch (e) {
      finish(e.toString());
    }
  }

  static Future<void> _releaseMic(MediaStream mic) async {
    try {
      await Future.wait(mic.getTracks().map((track) => track.stop()));
    } finally {
      await mic.dispose();
    }
  }

  void finish([String? message]) {
    if (!active) return;
    active = false;
    AndroidVoiceCall.stop(_id);
    unawaited(_events?.cancel());
    _timeout?.cancel();
    if (sent) bridge.sendCodexLive(_message('codex_voice_stop'));
    final mic = _mic;
    if (mic == null) {
      VoiceCallSlot.release(this);
    } else {
      unawaited(
        _releaseMic(mic).whenComplete(() => VoiceCallSlot.release(this)),
      );
    }
    final peer = _peer;
    if (peer != null) unawaited(peer.close().whenComplete(peer.dispose));
    if (message != null) status = message;
    notifyListeners();
  }
}
