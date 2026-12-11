import 'package:flutter/foundation.dart';

class CodexAccounts extends ChangeNotifier {
  List<String> servers = const [];
  String? selected;
  bool voice = false;
  bool voiceSettings = false;
  String? remaining;
  void announce(
    List<String> ids,
    bool supportsVoice, {
    bool supportsVoiceSettings = false,
  }) {
    if (listEquals(servers, ids) &&
        voice == supportsVoice &&
        voiceSettings == supportsVoiceSettings)
      return;
    voiceSettings = supportsVoiceSettings;
    servers = List.unmodifiable(ids);
    voice = supportsVoice;
    if (!ids.contains(selected)) {
      selected = ids.firstOrNull;
      remaining = null;
    }
    notifyListeners();
  }

  void disconnected() {
    voice = false;
    voiceSettings = false;
    remaining = null;
    notifyListeners();
  }

  void select(String id) {
    if (!servers.contains(id) || id == selected) return;
    selected = id;
    remaining = null;
    notifyListeners();
  }

  void updateUsage(Map<String, dynamic> message) {
    if (message['accountServer'] != selected) return;
    final usage = message['usage'] as Map<String, dynamic>?;
    final windows = <String>[];
    for (final entry in {'fiveHour': '5h', 'sevenDay': '7d'}.entries) {
      final used = usage?[entry.key]?['utilization'];
      if (used is num)
        windows.add('${entry.value} ${(100 - used).clamp(0, 100).round()}%');
    }
    remaining = windows.isEmpty ? '—' : windows.join(' · ');
    notifyListeners();
  }
}
