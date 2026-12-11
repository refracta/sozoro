package com.k9i.ccpocket

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Keeps an already user-initiated WebRTC microphone session in the foreground. */
class VoiceCallService : Service() {
    companion object {
        private const val CHANNEL = "sozoro_voice_calls"
        private const val NOTIFICATION = 0x534F5A
        private const val START = "start"
        private const val HANG_UP = "hangUp"
        private var callId: String? = null
        private var channel: MethodChannel? = null
        private var pendingStart: MethodChannel.Result? = null
        private var cancelAfterPromotion = false
        private var service: VoiceCallService? = null
        private var engine: FlutterEngine? = null

        fun attach(context: Context, flutter: FlutterEngine) {
            if (engine === flutter) return
            engine = flutter
            val control = MethodChannel(flutter.dartExecutor.binaryMessenger, "ccpocket/voice_call")
            channel = control
            control.setMethodCallHandler { call, result ->
                val id = call.argument<String>("id")
                if (id.isNullOrBlank()) {
                    result.error("missing_id", "Missing call ID", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    START -> {
                        if (callId != null) {
                            result.error("call_active", "A voice call is already active", null)
                            return@setMethodCallHandler
                        }
                        callId = id
                        pendingStart = result
                        cancelAfterPromotion = false
                        val intent = Intent(context, VoiceCallService::class.java).setAction(START)
                            .putExtra("id", id)
                        for (key in listOf("title", "connecting", "connected")) {
                            intent.putExtra(key, call.argument<String>(key))
                        }
                        try {
                            ContextCompat.startForegroundService(context, intent)
                        } catch (e: Exception) {
                            pendingStart = null
                            callId = null
                            result.error("voice_service_start", e.message, null)
                        }
                    }
                    "connected" -> {
                        if (callId == id) service?.markConnected()
                        result.success(null)
                    }
                    "stop" -> {
                        if (callId == id) end(context)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
            flutter.addEngineLifecycleListener(object : FlutterEngine.EngineLifecycleListener {
                override fun onPreEngineRestart() { if (engine === flutter) end(context) }
                override fun onEngineWillDestroy() {
                    if (engine !== flutter) return
                    end(context)
                    channel = null
                    engine = null
                }
            })
        }

        private fun end(context: Context) {
            if (pendingStart != null) {
                // A requested foreground service must publish its notification
                // before it may stop, even if the caller already hung up.
                cancelAfterPromotion = true
                return
            }
            callId = null
            context.stopService(Intent(context, VoiceCallService::class.java))
        }
    }

    private var owner: String? = null
    private var title = ""
    private var connecting = ""
    private var connected = ""
    private var connectedAt = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val id = intent?.getStringExtra("id")
        if (id == null || id != callId) {
            if (callId == null) stopSelf(startId)
            return START_NOT_STICKY
        }
        if (intent.action == HANG_UP) {
            channel?.invokeMethod(HANG_UP, id)
            end(this)
            return START_NOT_STICKY
        }
        owner = id
        service = this
        title = intent.getStringExtra("title").orEmpty()
        connecting = intent.getStringExtra("connecting").orEmpty()
        connected = intent.getStringExtra("connected").orEmpty()
        val manager = getSystemService(NotificationManager::class.java)
        val result = pendingStart
        pendingStart = null
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                manager.createNotificationChannel(NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_LOW))
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(NOTIFICATION, notification(id), ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            } else {
                startForeground(NOTIFICATION, notification(id))
            }
            if (cancelAfterPromotion) {
                result?.error("voice_call_ended", "Call ended", null)
                end(this)
                return START_NOT_STICKY
            }
            val channelVisible = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                manager.getNotificationChannel(CHANNEL).importance != NotificationManager.IMPORTANCE_NONE
            result?.success(NotificationManagerCompat.from(this).areNotificationsEnabled() && channelVisible)
        } catch (e: Exception) {
            result?.error("voice_service_start", e.message, null)
            end(this)
        }
        return START_NOT_STICKY
    }

    private fun markConnected() {
        val id = owner ?: return
        if (connectedAt == 0L) connectedAt = System.currentTimeMillis()
        getSystemService(NotificationManager::class.java).notify(NOTIFICATION, notification(id))
    }

    private fun notification(id: String): android.app.Notification {
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val stop = Intent(this, VoiceCallService::class.java).setAction(HANG_UP)
            .setData(Uri.Builder().scheme("sozoro-call").authority("end").appendPath(id).build())
            .putExtra("id", id)
        val builder = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_voice_call)
            .setContentTitle(title)
            .setContentText(if (connectedAt == 0L) connecting else connected)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setShowWhen(connectedAt != 0L)
            .setUsesChronometer(connectedAt != 0L)
            .setStyle(NotificationCompat.CallStyle.forOngoingCall(
                Person.Builder().setName(title).build(),
                PendingIntent.getService(this, 0, stop, flags)
            ))
        if (connectedAt != 0L) builder.setWhen(connectedAt)
        packageManager.getLaunchIntentForPackage(packageName)?.let { launch ->
            builder.setContentIntent(PendingIntent.getActivity(this, 0, launch, flags))
        }
        return builder.build()
    }

    override fun onDestroy() {
        if (service === this) {
            service = null
            if (callId != null && owner == callId) {
                channel?.invokeMethod(HANG_UP, owner)
                callId = null
            }
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }
}
