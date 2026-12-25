package pk.jointt.padelpartner

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val notificationSound = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_NOTIFICATION)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    /** Kept, because the sound stops if this is cleaned up while it plays. */
    private val tone: Ringtone? by lazy {
        RingtoneManager.getRingtone(this, toneUri())?.apply { audioAttributes = notificationSound }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannels()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "padel_partner/notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openSettings" -> {
                        openNotificationSettings()
                        result.success(null)
                    }
                    "playTone" -> {
                        tone?.play()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Players can turn each of these off in the phone's settings. The ids are
     *  the ones the server sends (functions/src/push.js).
     *
     *  Android never changes the sound of a channel that exists, so the ones with
     *  our own sound are new. They keep what the player chose for the old ones. */
    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        listOf(
            "messages" to "Messages",
            "games" to "Games",
            "tournaments" to "Tournaments",
            "friends" to "Friends",
        ).forEach { (id, name) ->
            val importance = manager.getNotificationChannel(id)?.importance
                ?: NotificationManager.IMPORTANCE_HIGH
            manager.createNotificationChannel(
                NotificationChannel("${id}_tone", name, importance).apply { setSound(toneUri(), notificationSound) }
            )
            manager.deleteNotificationChannel(id)
        }
    }

    /** By name, because the channels keep it and the number changes between builds. */
    private fun toneUri(): Uri = Uri.parse(
        "android.resource://$packageName/raw/${resources.getResourceEntryName(R.raw.padel_tone)}"
    )

    private fun openNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        }
        startActivity(intent)
    }
}
