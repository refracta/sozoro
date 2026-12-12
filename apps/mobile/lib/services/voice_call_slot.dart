import 'package:flutter/foundation.dart';

/// A device can route its microphone to one live call at a time.
abstract final class VoiceCallSlot {
  static final _owner = ValueNotifier<Object?>(null);
  static ValueListenable<Object?> get owner => _owner;

  static bool acquire(Object owner) {
    if (_owner.value != null) return false;
    _owner.value = owner;
    return true;
  }

  static void release(Object owner) {
    if (identical(_owner.value, owner)) _owner.value = null;
  }
}
