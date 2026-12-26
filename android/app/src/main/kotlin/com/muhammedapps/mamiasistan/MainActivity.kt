package com.muhammedapps.mamiasistan

import android.content.Context
import android.content.Intent
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.provider.AlarmClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/** Cihaz işlemleri. Kullanıcı onayı Dart tarafında alınır. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mami/device")
            .setMethodCallHandler { call, result ->
                val value = call.argument<String>("value").orEmpty()
                try {
                    when (call.method) {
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
