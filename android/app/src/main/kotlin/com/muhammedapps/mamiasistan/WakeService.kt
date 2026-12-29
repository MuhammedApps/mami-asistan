package com.muhammedapps.mamiasistan

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import org.vosk.android.RecognitionListener
import org.vosk.android.SpeechService
import java.io.File

/**
 * Uyandırma sözcüğü için sürekli, çevrimdışı dinleme (Vosk). Ses cihazdan
 * çıkmaz. Çalışırken bildirim gösterilir.
 */
class WakeService : Service(), RecognitionListener {
    companion object {
        /** Tanınan cümleler ve hatalar Dart tarafına buradan gider. */
        var listener: ((Map<String, String>) -> Unit)? = null
        private var instance: WakeService? = null
        private var paused = false

        /** Model bir kez yüklenir; dinleme her açıldığında beklenmez. */
        private var model: Model? = null

        fun setPaused(value: Boolean) {
            paused = value
            // Mikrofon tamamen bırakılır; yoksa sistemin konuşma tanıyıcısı
            // sessizlik duyabilir.
            instance?.let { if (value) it.stopRecording() else it.startRecording() }
        }

        fun modelAvailable(service: android.content.Context): Boolean =
            !service.assets.list(MODEL).isNullOrEmpty()

        /**
         * Kitaplıklar dosya yolu ister; paketteki klasör uygulama alanına
         * bir kez kopyalanır. Klasör pakette yoksa hata verir.
         */
        @Synchronized
        fun unpack(context: android.content.Context, name: String): File {
            val target = File(context.filesDir, name)
            val stamp = File(context.filesDir, "$name.surum")
            val version = context.packageManager
                .getPackageInfo(context.packageName, 0).lastUpdateTime.toString()
            if (stamp.exists() && stamp.readText() == version) return target
            target.deleteRecursively()
            check(!context.assets.list(name).isNullOrEmpty()) { "bu derlemede $name yok" }
            copyAsset(context, name, target)
            stamp.writeText(version)
            return target
        }

        private fun copyAsset(context: android.content.Context, path: String, target: File) {
            val children = context.assets.list(path).orEmpty()
            if (children.isEmpty()) {
                context.assets.open(path).use { input -> target.outputStream().use { input.copyTo(it) } }
            } else {
                target.mkdirs()
                for (child in children) copyAsset(context, "$path/$child", File(target, child))
            }
        }

        private const val MODEL = "model-tr"
        private const val CHANNEL = "mami_wake"
    }

    private var speech: SpeechService? = null
    private val main = Handler(Looper.getMainLooper())
    private var destroyed = false
    private var loading = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        instance = this
        try {
            startForeground(1001, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } catch (e: Exception) {
            report("error", "Arka plan dinleme başlatılamadı: ${e.message}")
            stopSelf()
            return START_NOT_STICKY
        }
        if (speech == null && !loading) load()
        // Uygulama kapatılırsa komutu işleyecek kimse kalmaz; yeniden başlatılmaz.
        return START_NOT_STICKY
    }

    private fun load() {
        if (model != null) {
            if (!paused) startRecording()
            report("state", "listening")
            return
        }
        loading = true
        Thread {
            try {
                val loaded = Model(unpack(this, MODEL).absolutePath)
                main.post {
                    loading = false
                    model = loaded
                    if (destroyed) return@post
                    if (!paused) startRecording()
                    report("state", "listening")
                }
            } catch (e: Exception) {
                main.post {
                    report("error", "Dinleme modeli yüklenemedi: ${e.message}")
                    stopSelf()
                }
            }
        }.start()
    }

    private fun startRecording() {
        val loaded = model ?: return
        if (speech != null) return
        try {
            speech = SpeechService(Recognizer(loaded, 16000f), 16000f).also { it.startListening(this) }
        } catch (e: Exception) {
            report("error", "Mikrofon açılamadı: ${e.message}")
            stopSelf()
        }
    }

    private fun stopRecording() {
        speech?.stop()
        speech?.shutdown()
        speech = null
    }

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, "Sesli uyandırma", NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("MAMI dinliyor")
            .setContentText("Uyandırma sözcüğü için mikrofon açık")
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    private fun report(type: String, value: String) {
        listener?.invoke(mapOf("type" to type, "value" to value))
    }

    override fun onResult(hypothesis: String) {
        val text = JSONObject(hypothesis).optString("text")
        if (text.isNotBlank()) report("text", text)
    }

    override fun onPartialResult(hypothesis: String) {
        val text = JSONObject(hypothesis).optString("partial")
        if (text.isNotBlank()) report("partial", text)
    }

    override fun onFinalResult(hypothesis: String) {}

    override fun onError(exception: Exception) {
        report("error", "Dinleme durdu: ${exception.message}")
        stopSelf()
    }

    override fun onTimeout() {}

    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    override fun onDestroy() {
        destroyed = true
        stopRecording()
        instance = null
        report("state", "stopped")
        super.onDestroy()
    }
}
