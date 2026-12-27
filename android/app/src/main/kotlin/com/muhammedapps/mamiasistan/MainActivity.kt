package com.muhammedapps.mamiasistan

import android.content.Context
import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.MediaPlayer
import android.net.Uri
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.provider.AlarmClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Locale

/** Cihaz işlemleri. Kullanıcı onayı Dart tarafında alınır. */
class MainActivity : FlutterActivity() {
    private val permissions = mapOf(
        "microphone" to Manifest.permission.RECORD_AUDIO,
        "camera" to Manifest.permission.CAMERA,
        "notifications" to Manifest.permission.POST_NOTIFICATIONS,
    )
    private var pendingPermissions: MethodChannel.Result? = null

    private fun permissionStatus(): Map<String, Boolean> =
        permissions.mapValues { checkSelfPermission(it.value) == PackageManager.PERMISSION_GRANTED }

    override fun onRequestPermissionsResult(code: Int, names: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, names, results)
        if (code != REQUEST) return
        pendingPermissions?.success(permissionStatus())
        pendingPermissions = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "mami/wake/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    WakeService.listener = { event -> runOnUiThread { events.success(event) } }
                }

                override fun onCancel(arguments: Any?) {
                    WakeService.listener = null
                }
            },
        )
        MethodChannel(messenger, "mami/wake").setMethodCallHandler { call, result ->
            val service = Intent(this, WakeService::class.java)
            try {
                when (call.method) {
                    "start" -> {
                        startForegroundService(service)
                        result.success(null)
                    }
                    "stop" -> {
                        stopService(service)
                        result.success(null)
                    }
                    "pause" -> {
                        WakeService.setPaused(call.arguments == true)
                        result.success(null)
                    }
                    "available" -> result.success(WakeService.modelAvailable(this))
                    "unpack" -> {
                        val name = call.arguments as String
                        Thread {
                            try {
                                val path = WakeService.unpack(this, name).absolutePath
                                runOnUiThread { result.success(path) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("failed", e.message, null) }
                            }
                        }.start()
                    }
                    "play" -> play(call.arguments as String, result)
                    "stopPlay" -> {
                        stopPlay()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("failed", "Dinleme başlatılamadı: ${e.message}", null)
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mami/device")
            .setMethodCallHandler { call, result ->
                val value = call.argument<String>("value").orEmpty()
                try {
                    when (call.method) {
                        "permissionStatus" -> result.success(permissionStatus())
                        "requestPermissions" -> {
                            val missing = permissions.values.filter {
                                checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
                            }
                            if (missing.isEmpty() || pendingPermissions != null) {
                                result.success(permissionStatus())
                            } else {
                                pendingPermissions = result
                                requestPermissions(missing.toTypedArray(), REQUEST)
                            }
                        }
                        "openAppSettings" -> {
                            startActivity(
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.fromParts("package", packageName, null),
                                ),
                            )
                            result.success(null)
                        }
                        "jpeg" -> {
                            // Kamera karesi (NV21) → döndürülmüş JPEG.
                            val data = call.argument<ByteArray>("bytes")!!
                            val width = call.argument<Int>("width")!!
                            val height = call.argument<Int>("height")!!
                            val rotation = call.argument<Int>("rotation")!!
                            frames.execute {
                                try {
                                    val jpeg = toJpeg(data, width, height, rotation)
                                    runOnUiThread { result.success(jpeg) }
                                } catch (e: Exception) {
                                    runOnUiThread { result.error("failed", e.message, null) }
                                }
                            }
                        }
                        "openApp" -> result.success(openApp(value))
                        "openSettings" -> {
                            startActivity(Intent(Settings.ACTION_SETTINGS))
                            result.success("Ayarlar açıldı.")
                        }
                        "setAlarm" -> result.success(setAlarm(value))
                        "torch" -> result.success(torch(value == "on"))
                        "setVolume" -> result.success(setVolume(value))
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("failed", "İşlem yapılamadı: ${e.message}", null)
                }
            }
    }

    override fun onDestroy() {
        // Arayüz yokken dinlemenin anlamı yok.
        if (isFinishing) stopService(Intent(this, WakeService::class.java))
        stopPlay()
        frames.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val REQUEST = 71
    }

    private val frames = java.util.concurrent.Executors.newSingleThreadExecutor()
    private var player: MediaPlayer? = null
    private var playing: MethodChannel.Result? = null

    private fun play(path: String, result: MethodChannel.Result) {
        stopPlay()
        val next = MediaPlayer()
        player = next
        playing = result
        next.setOnCompletionListener { stopPlay() }
        next.setOnErrorListener { _, _, _ ->
            stopPlay()
            true
        }
        try {
            next.setDataSource(path)
            next.prepare()
            next.start()
        } catch (e: Exception) {
            stopPlay()
        }
    }

    /** Çalmayı bitirir ve bekleyen Dart çağrısını tamamlar. */
    private fun stopPlay() {
        player?.release()
        player = null
        playing?.success(null)
        playing = null
    }

    private fun toJpeg(nv21: ByteArray, width: Int, height: Int, rotation: Int): ByteArray {
        val out = ByteArrayOutputStream()
        YuvImage(nv21, ImageFormat.NV21, width, height, null)
            .compressToJpeg(Rect(0, 0, width, height), 60, out)
        if (rotation % 360 == 0) return out.toByteArray()
        val bytes = out.toByteArray()
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        val turn = Matrix().apply { postRotate(rotation.toFloat()) }
        val rotated = Bitmap.createBitmap(bitmap, 0, 0, width, height, turn, true)
        val result = ByteArrayOutputStream()
        rotated.compress(Bitmap.CompressFormat.JPEG, 60, result)
        rotated.recycle()
        bitmap.recycle()
        return result.toByteArray()
    }

    private fun openApp(name: String): String {
        val tr = Locale.forLanguageTag("tr-TR")
        val wanted = name.trim().lowercase(tr)
        if (wanted.isEmpty()) return "Uygulama adı boş."
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val apps = packageManager.queryIntentActivities(launcher, 0).map {
            it.loadLabel(packageManager).toString() to it.activityInfo.packageName
        }
        val match = apps.firstOrNull { it.first.lowercase(tr) == wanted }
            ?: apps.firstOrNull { it.first.lowercase(tr).startsWith(wanted) }
            ?: return "\"$name\" adlı uygulama bulunamadı."
        val intent = packageManager.getLaunchIntentForPackage(match.second)
            ?: return "Uygulama açılamadı."
        startActivity(intent)
        return "${match.first} açıldı."
    }

    private fun setAlarm(time: String): String {
        val match = Regex("""^(\d{1,2})[:.](\d{2})$""").find(time.trim())
        val hour = match?.groupValues?.get(1)?.toInt()
        val minute = match?.groupValues?.get(2)?.toInt()
        if (hour == null || minute == null || hour > 23 || minute > 59) {
            return "Saat SS:DD biçiminde olmalı."
        }
        startActivity(
            Intent(AlarmClock.ACTION_SET_ALARM)
                .putExtra(AlarmClock.EXTRA_HOUR, hour)
                .putExtra(AlarmClock.EXTRA_MINUTES, minute)
                .putExtra(AlarmClock.EXTRA_MESSAGE, "MAMI"),
        )
        return "Alarm saat uygulamasına gönderildi."
    }

    private fun torch(on: Boolean): String {
        val camera = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val id = camera.cameraIdList.firstOrNull {
            camera.getCameraCharacteristics(it)
                .get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        } ?: return "Bu cihazda fener yok."
        camera.setTorchMode(id, on)
        return if (on) "Fener açıldı." else "Fener kapatıldı."
    }

    private fun setVolume(value: String): String {
        val percent = value.toIntOrNull()
        if (percent == null || percent !in 0..100) return "Ses düzeyi 0-100 arasında olmalı."
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        audio.setStreamVolume(
            AudioManager.STREAM_MUSIC,
            Math.round(max * percent / 100f),
            AudioManager.FLAG_SHOW_UI,
        )
        return "Medya sesi %$percent yapıldı."
    }
}
