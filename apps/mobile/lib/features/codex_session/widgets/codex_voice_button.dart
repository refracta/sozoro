import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

import '../../../services/bridge_service.dart';
import '../../../l10n/app_localizations.dart';

class CodexVoiceButton extends StatelessWidget {
  final String sessionId;
  const CodexVoiceButton({super.key, required this.sessionId});

  @override
  Widget build(BuildContext context) {
    final bridge = context.read<BridgeService?>();
    if (bridge == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: bridge.codexAccounts,
      builder: (context, _) {
        if (!bridge.codexAccounts.voice) return const SizedBox.shrink();
        return IconButton(
          key: const ValueKey('codex_voice_call'),
          icon: const Icon(Icons.phone_in_talk_outlined),
          tooltip: AppLocalizations.of(context).codexVoiceTalk,
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => _VoiceCall(bridge: bridge, sessionId: sessionId),
          ),
        );
      },
    );
  }
}

class _VoiceCall extends StatefulWidget {
  final BridgeService bridge;
  final String sessionId;
  const _VoiceCall({required this.bridge, required this.sessionId});
  @override
  State<_VoiceCall> createState() => _VoiceCallState();
}

class _VoiceCallState extends State<_VoiceCall> with WidgetsBindingObserver {
  final _id = const Uuid().v4();
  late final StreamSubscription<Map<String, dynamic>> _events;
  RTCPeerConnection? _peer;
  MediaStream? _mic;
  Timer? _timeout;
  bool _ended = false;
  bool _sent = false;
  String _status = 'Connecting…';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _events = widget.bridge.codexVoiceEvents.listen(_onEvent);
    _timeout = Timer(
      const Duration(seconds: 45),
      () => _finish('Voice connection timed out.'),
    );
    unawaited(_start());
  }

  Map<String, dynamic> _message(String type) => {
    'type': type,
    'sessionId': widget.sessionId,
    'callId': _id,
  };

  Future<void> _start() async {
    try {
      final mic = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true},
        'video': false,
      });
      if (_ended) {
        await _releaseMic(mic);
        return;
      }
      _mic = mic;
      final peer = await createPeerConnection({
        'sdpSemantics': 'unified-plan',
        'iceServers': <dynamic>[],
      });
      if (_ended) {
        await peer.close();
        await peer.dispose();
        return;
      }
      _peer = peer;
      peer.onConnectionState = (state) {
        if (_ended) return;
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _timeout?.cancel();
          if (mounted) setState(() => _status = 'Talk to Codex');
        }
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed ||
            state ==
                RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          _finish('Voice disconnected.');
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
      if (_ended) return;
      if (sdp == null) throw StateError('Missing voice connection offer.');
      _sent = widget.bridge.sendCodexLive({
        ..._message('codex_voice_start'),
        'sdp': sdp,
      });
      if (!_sent) _finish('Bridge disconnected.');
    } catch (e) {
      _finish(e.toString());
    }
  }

  Future<void> _onEvent(Map<String, dynamic> msg) async {
    if (_ended) return;
    if (msg['event'] == 'disconnected') {
      _finish('Bridge disconnected.');
      return;
    }
    if (msg['callId'] != _id || msg['sessionId'] != widget.sessionId) return;
    try {
      switch (msg['event']) {
        case 'sdp':
          await _peer?.setRemoteDescription(
            RTCSessionDescription(msg['value'] as String, 'answer'),
          );
        case 'closed':
          _finish('Call ended.');
        case 'error':
          _finish(msg['value']?.toString() ?? 'Voice unavailable.');
      }
    } catch (e) {
      _finish(e.toString());
    }
  }

  static Future<void> _releaseMic(MediaStream mic) async {
    for (final track in mic.getTracks()) {
      await track.stop();
    }
    await mic.dispose();
  }

  void _finish([String? message]) {
    if (_ended) return;
    _ended = true;
    _timeout?.cancel();
    if (_sent) widget.bridge.sendCodexLive(_message('codex_voice_stop'));
    final mic = _mic;
    if (mic != null) unawaited(_releaseMic(mic));
    final peer = _peer;
    if (peer != null) unawaited(peer.close().whenComplete(peer.dispose));
    if (message != null && mounted) setState(() => _status = message);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _sent) _finish('Call ended.');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _finish();
    _events.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(AppLocalizations.of(context).codexVoiceTitle),
    content: Text(switch (_status) {
      'Connecting…' => AppLocalizations.of(context).codexVoiceConnecting,
      'Talk to Codex' => AppLocalizations.of(context).codexVoiceTalk,
      'Call ended.' => AppLocalizations.of(context).codexVoiceEnded,
      'Voice disconnected.' => AppLocalizations.of(context).codexVoiceLost,
      'Voice connection timed out.' => AppLocalizations.of(
        context,
      ).codexVoiceTimeout,
      _ => _status,
    }),
    actions: [
      TextButton(
        key: const ValueKey('codex_voice_end'),
        onPressed: () => Navigator.pop(context),
        child: Text(
          _ended
              ? MaterialLocalizations.of(context).closeButtonLabel
              : AppLocalizations.of(context).codexVoiceEnd,
        ),
      ),
    ],
  );
}
