package com.muhammedapps.mamiasistan

import android.app.Notification
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.provider.DocumentsContract
import android.service.notification.NotificationListenerService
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
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.location.LocationManager
import android.os.Handler
import android.os.Looper
import android.provider.AlarmClock
import android.provider.CalendarContract
import android.provider.ContactsContract
import android.view.KeyEvent
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeParseException
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Locale
import android.print.PrintManager
import android.text.TextUtils
import android.webkit.WebView
import android.webkit.WebViewClient
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal

/** Güçlü çevrim dışı dinleme için 16 kHz, tek kanal, 16 bit ham ses. */
private class Microphone : EventChannel.StreamHandler {
    @Volatile
    private var running = false
    private var thread: Thread? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val main = Handler(Looper.getMainLooper())
        val size = maxOf(
            AudioRecord.getMinBufferSize(
                16000, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT,
            ),
            6400,
        )
        val record = try {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                16000,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                size,
            )
        } catch (e: SecurityException) {
            events.error("mic", "Mikrofon izni yok.", null)
            return
        }
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            events.error("mic", "Mikrofon açılamadı; izni kontrol edin.", null)
            return
        }
        running = true
        thread = Thread {
            val buffer = ByteArray(3200)
            try {
                record.startRecording()
                while (running) {
                    val count = record.read(buffer, 0, buffer.size)
                    if (count <= 0) break
                    val chunk = buffer.copyOf(count)
                    main.post { if (running) events.success(chunk) }
                }
            } finally {
                record.release()
                if (running) main.post { events.endOfStream() }
            }
        }.also { it.start() }
    }

    override fun onCancel(arguments: Any?) {
        running = false
        thread = null
    }
}

/** Cihaz işlemleri. Kullanıcı onayı Dart tarafında alınır. */
class MainActivity : FlutterActivity() {
    private val permissions = mapOf(
        "microphone" to Manifest.permission.RECORD_AUDIO,
        "camera" to Manifest.permission.CAMERA,
        "notifications" to Manifest.permission.POST_NOTIFICATIONS,
        "contacts" to Manifest.permission.READ_CONTACTS,
    )
    private var pendingPermissions: MethodChannel.Result? = null

    private var pendingMic: MethodChannel.Result? = null

    /** Yalnızca mikrofon iznini ister. */
    private fun microphone(result: MethodChannel.Result) {
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
        } else if (pendingMic == null) {
            pendingMic = result
            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), MIC)
        } else {
            result.success(false)
        }
    }

    private var pendingCity: MethodChannel.Result? = null

    /** Yaklaşık konumdan il adı. İzin yalnızca [ask] true ise sorulur. */
    private fun city(ask: Boolean, result: MethodChannel.Result) {
        if (checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            locate(result)
        } else if (ask && pendingCity == null) {
            pendingCity = result
            requestPermissions(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION), LOCATION)
        } else {
            result.error("denied", "Konum izni verilmedi.", null)
        }
    }

    private fun locate(result: MethodChannel.Result) {
        try {
            val manager = getSystemService(LocationManager::class.java)
            if (!manager.isLocationEnabled) {
                result.error("off", "Telefonun konumu kapalı.", null)
                return
            }
            val provider = listOf(
                LocationManager.FUSED_PROVIDER,
                LocationManager.NETWORK_PROVIDER,
                LocationManager.GPS_PROVIDER,
            ).firstOrNull { it in manager.allProviders && manager.isProviderEnabled(it) }
            if (provider == null) {
                result.error("off", "Konum sağlayıcı yok.", null)
                return
            }
            manager.getCurrentLocation(provider, null, mainExecutor) { current ->
                val place = current ?: manager.getLastKnownLocation(provider)
                if (place == null) {
                    result.error("unknown", "Konum bulunamadı.", null)
                } else {
                    name(place, result)
                }
            }
        } catch (e: SecurityException) {
            result.error("denied", "Konum izni verilmedi.", null)
        }
    }

    private fun name(place: Location, result: MethodChannel.Result) {
        try {
            Geocoder(this, Locale.forLanguageTag("tr-TR")).getFromLocation(
                place.latitude,
                place.longitude,
                1,
                object : Geocoder.GeocodeListener {
                    override fun onGeocode(found: MutableList<Address>) {
                        val a = found.firstOrNull()
                        val city = a?.adminArea ?: a?.subAdminArea ?: a?.locality ?: ""
                        runOnUiThread { result.success(city) }
                    }

                    override fun onError(message: String?) {
                        runOnUiThread { result.error("unknown", "Şehir adı bulunamadı.", null) }
                    }
                },
            )
        } catch (e: Exception) {
            result.error("unknown", "Şehir adı bulunamadı.", null)
        }
    }

    private var printView: WebView? = null

    /** Android'in yazdırma ekranı (Wi-Fi yazıcılar sistemden bulunur). */
    private fun printText(text: String, result: MethodChannel.Result) {
        val view = WebView(this)
        view.webViewClient = object : WebViewClient() {
            override fun onPageFinished(v: WebView, url: String) {
                getSystemService(PrintManager::class.java)
                    .print("MAMI", v.createPrintDocumentAdapter("MAMI"), null)
                printView = null
            }
        }
        val escaped = TextUtils.htmlEncode(text)
        view.loadDataWithBaseURL(
            null,
            "<pre style=\"white-space:pre-wrap;font:14px sans-serif\">$escaped</pre>",
            "text/html",
            "utf-8",
            null,
        )
        printView = view
        result.success(null)
    }

    /** Parmak izi sorar; yalnızca başarılı okumada true döner. */
    private fun authenticate(result: MethodChannel.Result) {
        var answered = false
        fun answer(block: () -> Unit) {
            if (!answered) {
                answered = true
                block()
            }
        }
        try {
            BiometricPrompt.Builder(this)
                .setTitle("Bilgisayarın kilidini aç")
                .setSubtitle("Parmak izinizi okutun")
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .setNegativeButton("Vazgeç", mainExecutor) { _, _ -> answer { result.success(false) } }
                .build()
                .authenticate(
                    CancellationSignal(),
                    mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) {
                            answer { result.success(true) }
                        }

                        override fun onAuthenticationError(code: Int, message: CharSequence) {
                            answer { result.error("biometric", message.toString(), null) }
                        }
                    },
                )
        } catch (e: Exception) {
            answer { result.error("biometric", e.message, null) }
        }
    }

    private fun permissionStatus(): Map<String, Boolean> =
        permissions.mapValues { checkSelfPermission(it.value) == PackageManager.PERMISSION_GRANTED }

    override fun onRequestPermissionsResult(code: Int, names: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, names, results)
        if (code == MIC) {
            pendingMic?.success(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pendingMic = null
            return
        }
        if (code == LOCATION) {
            val result = pendingCity ?: return
            pendingCity = null
            if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
                locate(result)
            } else {
                result.error("denied", "Konum izni verilmedi.", null)
            }
            return
        }
        if (code != REQUEST) return
        pendingPermissions?.success(permissionStatus())
        pendingPermissions = null
    }

    private var saving: Pair<ByteArray, MethodChannel.Result>? = null
    private var folderResult: MethodChannel.Result? = null

    private fun prefs() = getSharedPreferences("mami", Context.MODE_PRIVATE)

    private fun folderName(): String? =
        prefs().getString("folder", null)?.let {
            DocumentsContract.getTreeDocumentId(Uri.parse(it)).substringAfter(':')
        }

    /** Seçilen klasördeki dosyalar (en çok 4 alt düzey). Klasör yoksa null. */
    private fun listFiles(): List<Map<String, Any>>? {
        val tree = prefs().getString("folder", null)?.let(Uri::parse) ?: return null
        val found = mutableListOf<Map<String, Any>>()
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        )
        fun walk(id: String, level: Int) {
            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id)
            contentResolver.query(children, columns, null, null, null)?.use { c ->
                while (c.moveToNext() && found.size < 5000) {
                    val child = c.getString(0)
                    val name = c.getString(1) ?: continue
                    if (name.startsWith(".")) continue
                    val mime = c.getString(2) ?: "*/*"
                    if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                        if (level < 4) walk(child, level + 1)
                    } else {
                        found.add(
                            mapOf(
                                "name" to name,
                                "modified" to c.getLong(3),
                                "mime" to mime,
                                "uri" to DocumentsContract.buildDocumentUriUsingTree(tree, child).toString(),
                            ),
                        )
                    }
                }
            }
        }
        return try {
            walk(DocumentsContract.getTreeDocumentId(tree), 0)
            found
        } catch (e: SecurityException) {
            null
        }
    }

    /** Bildirim erişimi verilmemişse null. İçerik saklanmaz. */
    private fun readNotifications(): List<Map<String, Any>>? {
        val manager = getSystemService(NotificationManager::class.java)
        val component = ComponentName(this, NotificationReader::class.java)
        if (!manager.isNotificationListenerAccessGranted(component)) return null
        val active = NotificationReader.instance?.activeNotifications
        if (active == null) {
            NotificationListenerService.requestRebind(component)
            return emptyList()
        }
        return active.sortedByDescending { it.postTime }.mapNotNull { item ->
            val n = item.notification
            if (item.packageName == packageName || item.isOngoing ||
                n.flags and Notification.FLAG_GROUP_SUMMARY != 0
            ) {
                return@mapNotNull null
            }
            val title = n.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
            val text = n.extras.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
            if (title.isBlank() && text.isBlank()) return@mapNotNull null
            val label = try {
                packageManager.getApplicationLabel(
                    packageManager.getApplicationInfo(item.packageName, 0),
                ).toString()
            } catch (e: PackageManager.NameNotFoundException) {
                item.packageName
            }
            mapOf(
                "app" to label,
                "title" to title,
                "text" to text,
                "message" to (n.category == Notification.CATEGORY_MESSAGE),
            )
        }
    }

    /** Yedek dosyasını kullanıcının seçtiği yere yazar. */
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == FOLDER) {
            val tree = data?.data
            if (resultCode == RESULT_OK && tree != null) {
                // Yalnızca seçilen klasöre, yalnızca okuma izni.
                contentResolver.takePersistableUriPermission(tree, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                prefs().edit().putString("folder", tree.toString()).apply()
            }
            folderResult?.success(folderName())
            folderResult = null
            return
        }
        if (requestCode != SAVE) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (bytes, result) = saving ?: return
        saving = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        try {
            contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
            result.success(true)
        } catch (e: Exception) {
            result.error("failed", "Yedek yazılamadı: ${e.message}", null)
        }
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
        if (intent?.action == Intent.ACTION_ASSIST) assist = true
        EventChannel(messenger, "mami/mic").setStreamHandler(Microphone())
        MethodChannel(messenger, "mami/assist").setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    result.success(assist)
                    assist = false
                }
                "settings" -> try {
                    startActivity(Intent(android.provider.Settings.ACTION_VOICE_INPUT_SETTINGS))
                    result.success(null)
                } catch (e: Exception) {
                    result.error("assist", e.message, null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(messenger, "mami/print").setMethodCallHandler { call, result ->
            if (call.method == "text") {
                printText(call.arguments as? String ?: "", result)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(messenger, "mami/biometric").setMethodCallHandler { call, result ->
            if (call.method == "auth") authenticate(result) else result.notImplemented()
        }
        MethodChannel(messenger, "mami/wake").setMethodCallHandler { call, result ->
            val service = Intent(this, WakeService::class.java)
            try {
                when (call.method) {
                    "start" -> {
                        WakeService.setPaused(false)
                        service.putExtra("word", call.arguments as? String)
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
                    "pending" -> result.success(WakeService.takePending())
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
                        "microphone" -> microphone(result)
                        "city" -> city(value == "true", result)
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
                        "saveFile" -> {
                            saving = call.argument<ByteArray>("bytes")!! to result
                            startActivityForResult(
                                Intent(Intent.ACTION_CREATE_DOCUMENT)
                                    .addCategory(Intent.CATEGORY_OPENABLE)
                                    .setType("application/octet-stream")
                                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                                SAVE,
                            )
                        }
                        "pickFolder" -> {
                            folderResult = result
                            startActivityForResult(
                                Intent(Intent.ACTION_OPEN_DOCUMENT_TREE),
                                FOLDER,
                            )
                        }
                        "folderName" -> result.success(folderName())
                        "listFiles" -> frames.execute {
                            val files = listFiles()
                            runOnUiThread { result.success(files) }
                        }
                        "viewFile" -> result.success(
                            launch(
                                Intent(Intent.ACTION_VIEW)
                                    .setDataAndType(
                                        Uri.parse(call.argument<String>("uri")),
                                        call.argument<String>("mime"),
                                    )
                                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
                                "${call.argument<String>("name")} açıldı.",
                            ),
                        )
                        "notifications" -> result.success(readNotifications())
                        "openNotificationAccess" -> {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                            result.success(null)
                        }
                        "listApps" -> result.success(listApps())
                        "openPackage" -> result.success(openPackage(value))
                        "openSettings" -> {
                            startActivity(Intent(Settings.ACTION_SETTINGS))
                            result.success("Ayarlar açıldı.")
                        }
                        "setAlarm" -> result.success(setAlarm(value))
                        "torch" -> result.success(torch(value == "on"))
                        "setVolume" -> result.success(setVolume(value))
                        "dial" -> result.success(dial(value))
                        "sms" -> result.success(sms(value))
                        "whatsapp" -> result.success(whatsapp(value))
                        "media" -> result.success(media(value))
                        "navigate" -> result.success(navigate(value))
                        "calendar" -> result.success(calendar(value))
                        "timer" -> result.success(timer(value))
                        "overlayStatus" -> result.success(Settings.canDrawOverlays(this))
                        "openOverlaySettings" -> {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    Uri.fromParts("package", packageName, null),
                                ),
                            )
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("failed", "İşlem yapılamadı: ${e.message}", null)
                }
            }
    }

    override fun onDestroy() {
        // Dinleme sürer; "Hey MAMI" uygulamayı yeniden açar.
        WakeService.listener = null
        stopPlay()
        frames.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val REQUEST = 71
        const val SAVE = 72
        const val FOLDER = 73
        const val LOCATION = 74
        const val MIC = 75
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

    private fun listApps(): List<Map<String, String>> {
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return packageManager.queryIntentActivities(launcher, 0).map {
            mapOf(
                "label" to it.loadLabel(packageManager).toString(),
                "package" to it.activityInfo.packageName,
            )
        }
    }

    private fun openPackage(name: String): String {
        val intent = packageManager.getLaunchIntentForPackage(name)
            ?: return "Uygulama açılamadı."
        val label = packageManager
            .getApplicationLabel(packageManager.getApplicationInfo(name, 0))
        return launch(intent, "$label açıldı.")
    }

    private fun setAlarm(time: String): String {
        val match = Regex("""^(\d{1,2})[:.](\d{2})$""").find(time.trim())
        val hour = match?.groupValues?.get(1)?.toInt()
        val minute = match?.groupValues?.get(2)?.toInt()
        if (hour == null || minute == null || hour > 23 || minute > 59) {
            return "Saat SS:DD biçiminde olmalı."
        }
        return launch(
            Intent(AlarmClock.ACTION_SET_ALARM)
                .putExtra(AlarmClock.EXTRA_HOUR, hour)
                .putExtra(AlarmClock.EXTRA_MINUTES, minute)
                .putExtra(AlarmClock.EXTRA_MESSAGE, "MAMI"),
            "Alarm saat uygulamasına gönderildi.",
        )
    }

    private var assist = false

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == Intent.ACTION_ASSIST) assist = true
    }

    override fun onResume() {
        super.onResume()
        WakeService.visible = true
    }

    override fun onPause() {
        WakeService.visible = false
        super.onPause()
    }

    /** Android, arkadaki uygulamanın ekran açmasını sessizce engeller. */
    private fun launch(intent: Intent, done: String): String {
        if (!WakeService.visible && !Settings.canDrawOverlays(this)) {
            return "Arkadayken ekran açamıyorum. MAMI'yi öne getirin ya da Ayarlar'dan " +
                "\"Diğer uygulamaların üzerinde göster\" iznini verin."
        }
        return try {
            startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            done
        } catch (e: ActivityNotFoundException) {
            "Bu işi yapacak bir uygulama bulunamadı."
        }
    }

    /** Aday adlar "|" ile ayrılır. Bulunamazsa ikinci değer hata metnidir. */
    private fun findNumber(who: String): Pair<Pair<String, String>?, String> {
        val candidates = who.split('|').map { it.trim() }.filter { it.isNotEmpty() }
        val first = candidates.firstOrNull() ?: return null to "Kimi arayacağımı anlamadım."
        if (first.matches(Regex("""\+?[\d ()-]{3,}"""))) {
            val number = first.filter { it.isDigit() || it == '+' }
            return (first to number) to ""
        }
        if (checkSelfPermission(Manifest.permission.READ_CONTACTS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return null to "Rehber izni yok. Ayarlar bölümünden verin."
        }
        val tr = Locale.forLanguageTag("tr-TR")
        val contacts = mutableListOf<Pair<String, String>>()
        contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER,
            ),
            null,
            null,
            ContactsContract.CommonDataKinds.Phone.IS_SUPER_PRIMARY + " DESC",
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val name = cursor.getString(0) ?: continue
                val number = cursor.getString(1) ?: continue
                contacts.add(name to number)
            }
        }
        // Önce tüm adaylarda tam ad, sonra "Ali" → "Ali Kaya" gibi ön ad.
        for (exact in listOf(true, false)) {
            for (candidate in candidates) {
                val wanted = candidate.lowercase(tr)
                val found = contacts.filter {
                    val name = it.first.lowercase(tr).trim()
                    if (exact) name == wanted else name.startsWith("$wanted ")
                }.distinctBy { it.first }
                if (found.size == 1) return found.first() to ""
                if (found.size > 1) {
                    val names = found.take(4).joinToString(", ") { it.first }
                    return null to "Birden fazla kişi var: $names. Tam adını söyleyin."
                }
            }
        }
        return null to "\"$first\" rehberde bulunamadı."
    }

    private fun dial(who: String): String {
        val (contact, error) = findNumber(who)
        if (contact == null) return error
        return launch(
            Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", contact.second, null)),
            "${contact.first} için arama ekranı açıldı; ara tuşuna basın.",
        )
    }

    private fun sms(value: String): String {
        val (contact, error) = findNumber(value.substringBefore('\n'))
        if (contact == null) return error
        return launch(
            Intent(Intent.ACTION_SENDTO, Uri.fromParts("smsto", contact.second, null))
                .putExtra("sms_body", value.substringAfter('\n', "")),
            "${contact.first} için SMS hazır; gönder tuşuna basın.",
        )
    }

    private fun whatsapp(value: String): String {
        val (contact, error) = findNumber(value.substringBefore('\n'))
        if (contact == null) return error
        // wa.me ülke kodlu ve yalnız rakam ister.
        var number = contact.second.filter { it.isDigit() }
        if (!contact.second.trim().startsWith("+")) {
            number = when {
                number.startsWith("00") -> number.substring(2)
                number.length == 11 && number.startsWith("0") -> "9$number"
                number.length == 10 && number.startsWith("5") -> "90$number"
                else -> number
            }
        }
        val uri = Uri.parse("https://wa.me/$number").buildUpon()
            .appendQueryParameter("text", value.substringAfter('\n', ""))
            .build()
        val installed = listOf("com.whatsapp", "com.whatsapp.w4b").firstOrNull {
            packageManager.getLaunchIntentForPackage(it) != null
        }
        return launch(
            Intent(Intent.ACTION_VIEW, uri).setPackage(installed),
            "${contact.first} için WhatsApp mesajı hazır; gönder tuşuna basın.",
        )
    }

    /** Müzik uygulaması arkadayken de çalışır. */
    private fun media(value: String): String {
        val (key, done) = when (value) {
            "play" -> KeyEvent.KEYCODE_MEDIA_PLAY to "Devam ediyor."
            "pause" -> KeyEvent.KEYCODE_MEDIA_PAUSE to "Durduruldu."
            "next" -> KeyEvent.KEYCODE_MEDIA_NEXT to "Sonraki parça."
            "previous" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS to "Önceki parça."
            else -> return "Bilinmeyen müzik komutu."
        }
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, key))
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, key))
        return done
    }

    private fun navigate(place: String): String = launch(
        Intent(Intent.ACTION_VIEW, Uri.parse("geo:0,0?q=" + Uri.encode(place))),
        "Haritada açıldı: $place. Yol tarifi düğmesine basın.",
    )

    private fun calendar(value: String): String {
        val title = value.substringBefore('\n').trim()
        val start = try {
            LocalDateTime.parse(value.substringAfter('\n', "").trim())
                .atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        } catch (e: DateTimeParseException) {
            return "Tarih anlaşılamadı."
        }
        return launch(
            Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI)
                .putExtra(CalendarContract.Events.TITLE, title)
                .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, start)
                .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, start + 3_600_000),
            "Takvim açıldı; kaydet'e basın.",
        )
    }

    private fun timer(value: String): String {
        val seconds = value.toIntOrNull()
        if (seconds == null || seconds !in 1..86400) return "Süre 1 saniye ile 24 saat arasında olmalı."
        return launch(
            Intent(AlarmClock.ACTION_SET_TIMER)
                .putExtra(AlarmClock.EXTRA_LENGTH, seconds)
                .putExtra(AlarmClock.EXTRA_MESSAGE, "MAMI")
                .putExtra(AlarmClock.EXTRA_SKIP_UI, true),
            "Zamanlayıcı başlatıldı.",
        )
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
