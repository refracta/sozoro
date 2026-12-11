import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/app_localizations.dart';
import '../utils/platform_helper.dart';

class AndroidVoiceCall {
  static const _channel = MethodChannel('ccpocket/voice_call');
  static final activeId = ValueNotifier<String?>(null);
  static bool get supported => isAndroidPlatform && isMobileHost;
  static const notificationId = 0x534F5A;

  static void onHangUp(void Function(String)? callback) {
    if (!supported) return;
    _channel.setMethodCallHandler(
      callback == null
          ? null
          : (event) async {
              if (event.method == 'hangUp' && event.arguments is String) {
                callback(event.arguments as String);
              }
            },
    );
  }

  static Future<void> requestNotificationPermission() async {
    final notifications = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await notifications?.requestNotificationsPermission();
  }

  static Future<bool> start(String id, AppLocalizations l10n) async {
    final visible = await _channel.invokeMethod<bool>('start', {
      'id': id,
      'title': l10n.codexVoiceTitle,
      'connecting': l10n.codexVoiceConnecting,
      'connected': l10n.codexVoiceActive,
    });
    return visible == true;
  }

  static void connected(String id) {
    if (activeId.value == id)
      _channel.invokeMethod<void>('connected', {'id': id}).ignore();
  }

  static void stop(String id) {
    if (!supported) return;
    if (activeId.value == id) activeId.value = null;
    _channel.invokeMethod<void>('stop', {'id': id}).ignore();
  }
}
