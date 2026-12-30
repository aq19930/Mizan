package com.mizan.app.mobile

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.os.*
import android.provider.Telephony
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.flutter.FlutterInjector

private const val CHANNEL = "mizan/sms"
private const val REVIEW = "com.mizan.app.mobile.REVIEW"
private fun Context.allowed() = checkSelfPermission(Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private lateinit var channel: MethodChannel
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "allowed" -> result.success(allowed())
                "enable" -> {
                    if (allowed()) result.success(true)
                    else if (pending != null) result.success(false)
                    else {
                        pending = result
                        requestPermissions(arrayOf(Manifest.permission.RECEIVE_SMS), 731)
                    }
                }
                "launch" -> {
                    val review = intent.action == REVIEW
                    if (review) intent.action = null
                    result.success(review)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == REVIEW) channel.invokeMethod("review", null)
    }
    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 731) {
            pending?.success(allowed())
            pending = null
        }
    }
}

class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION || !context.allowed()) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (parts.isEmpty()) return
        val text = parts.joinToString("") { it.messageBody.orEmpty() }
        if (text.length !in 3..4000 || !Regex("ريال|ر[. ]?س|SAR|﷼", RegexOption.IGNORE_CASE).containsMatchIn(text)) return
        val app = context.applicationContext
        val pending = goAsync()
        val handler = Handler(Looper.getMainLooper())
        var engine: FlutterEngine? = null
        var finished = false
        fun finish() {
            if (finished) return
            finished = true
            pending.finish()
            handler.post { engine?.destroy() }
        }
        handler.postDelayed({ finish() }, 8500)
        try {
            val worker = FlutterEngine(app)
            engine = worker
            MethodChannel(worker.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
                when (call.method) {
                    "message" -> result.success(mapOf("text" to text, "sender" to parts.first().originatingAddress.orEmpty(), "time" to parts.first().timestampMillis))
                    "done" -> {
                        result.success(null)
                        try {
                            if (call.arguments == true) notifyReview(app)
                        } finally { finish() }
                    }
                    else -> result.notImplemented()
                }
            }
            val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
            worker.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, "smsMain"))
        } catch (_: Exception) { finish() }
    }

    private fun notifyReview(app: Context) {
        val manager = app.getSystemService(NotificationManager::class.java)
        val id = "financial_review"
        if (Build.VERSION.SDK_INT >= 26)
            manager.createNotificationChannel(NotificationChannel(id, "مراجعة العمليات", NotificationManager.IMPORTANCE_HIGH))
        val tap = PendingIntent.getActivity(app, 731, Intent(app, MainActivity::class.java)
            .setAction(REVIEW).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(app, id) else Notification.Builder(app)
        manager.notify(731, builder.setSmallIcon(app.applicationInfo.icon)
            .setContentTitle("ميزان • رسالة مالية جديدة")
            .setContentText("اضغط لمراجعة الاقتراح والموافقة على الإضافة أو رفضها")
            .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true).setContentIntent(tap).build())
    }
}
