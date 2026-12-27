package et.aac.ethiopian_aac

import android.app.Activity
import android.app.ActivityManager
import android.app.admin.DevicePolicyManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

class MainActivity : FlutterActivity(), TextToSpeech.OnInitListener {
    companion object {
        const val KIOSK_PREFS = "aac_kiosk_prefs"
        const val KEY_DEDICATED_MODE = "dedicated_mode_enabled"
        private const val REQUEST_PICK_AUDIO = 9401
        @Volatile
        var isInForeground: Boolean = false
    }

    private val CHANNEL = "et.aac/tts"
    private var tts: TextToSpeech? = null
    private var isTtsInitialized = false
    private var methodChannel: MethodChannel? = null
    private var pendingAudioPickResult: MethodChannel.Result? = null
    private val amharicLocale = Locale("am", "ET")
    private val englishLocale = Locale.US
    private val oromoLocale = Locale("om", "ET")
    private val tigrignaLocale = Locale("ti", "ET")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tts = TextToSpeech(this, this)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkAmharicStatus" -> {
                    result.success(getLanguageStatus("am"))
                }
                "checkLanguageStatus" -> {
                    val lang = call.argument<String>("language") ?: "am"
                    result.success(getLanguageStatus(lang))
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    val utteranceId = call.argument<String>("utteranceId") ?: "utt_${System.currentTimeMillis()}"
                    val lang = call.argument<String>("language") ?: "am"
                    result.success(speakText(text, utteranceId, lang))
                }
                "stop" -> {
                    tts?.stop()
                    result.success(true)
                }
                "openTtsSettings" -> {
                    openTtsSettings()
                    result.success(true)
                }
                "installTtsData" -> {
                    installTtsData()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        AutoUpdateManager.schedule(this, triggerImmediate = true)

        val deviceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "et.aac/device")
        deviceChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setKeepScreenOn" -> {
                    val keepOn = call.argument<Boolean>("keepOn") ?: false
                    runOnUiThread {
                        if (keepOn) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                "getDeviceInfo" -> {
                    result.success(
                        mapOf(
                            "manufacturer" to (Build.MANUFACTURER ?: ""),
                            "model" to (Build.MODEL ?: ""),
                            "release" to (Build.VERSION.RELEASE ?: ""),
                            "sdkInt" to Build.VERSION.SDK_INT
                        )
                    )
                }
                "getKioskCapabilities" -> {
                    result.success(getKioskCapabilities())
                }
                "startKioskMode" -> {
                    result.success(startKioskMode())
                }
                "stopKioskMode" -> {
                    result.success(stopKioskMode())
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        val file = File(path)
                        java.util.concurrent.Executors.newSingleThreadExecutor().execute {
                            val ok = AutoUpdateManager.installApk(this, file)
                            runOnUiThread { result.success(ok) }
                        }
                    }
                }
                "scheduleAutoUpdate" -> {
                    val immediate = call.argument<Boolean>("immediate") ?: false
                    AutoUpdateManager.schedule(this, triggerImmediate = immediate)
                    result.success(true)
                }
                "pickAudioFile" -> {
                    if (pendingAudioPickResult != null) {
                        result.error("ALREADY_ACTIVE", "Audio picker already active", null)
                    } else {
                        pendingAudioPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "audio/*"
                        }
                        try {
                            startActivityForResult(intent, REQUEST_PICK_AUDIO)
                        } catch (e: Exception) {
                            pendingAudioPickResult = null
                            result.success(null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        isInForeground = true
        AutoUpdateManager.resumePendingInstallIfReady(this)
        val prefs = getSharedPreferences(KIOSK_PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_DEDICATED_MODE, false)) {
            val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
            if (dpm?.isDeviceOwnerApp(packageName) == true &&
                getLockTaskModeState() == ActivityManager.LOCK_TASK_MODE_NONE
            ) {
                startKioskMode()
            } else {
                applyImmersiveSystemUi(true)
            }
        }
    }

    override fun onPause() {
        isInForeground = false
        super.onPause()
    }

    private fun getLockTaskModeState(): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return 0
        }
        val am = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        return am?.lockTaskModeState ?: ActivityManager.LOCK_TASK_MODE_NONE
    }

    private fun getKioskCapabilities(): Map<String, Any> {
        val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
        val isDeviceOwner = dpm?.isDeviceOwnerApp(packageName) == true
        val isLockTaskPermitted = dpm?.isLockTaskPermitted(packageName) == true
        return mapOf(
            "isDeviceOwner" to isDeviceOwner,
            "isLockTaskPermitted" to isLockTaskPermitted,
            "lockTaskModeState" to getLockTaskModeState(),
            "sdkInt" to Build.VERSION.SDK_INT,
            "isLockTaskSupported" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP)
        )
    }

    private fun startKioskMode(): Map<String, Any> {
        val prefs = getSharedPreferences(KIOSK_PREFS, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(KEY_DEDICATED_MODE, true).apply()

        val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
        val isDeviceOwner = dpm?.isDeviceOwnerApp(packageName) == true
        if (isDeviceOwner && dpm != null) {
            val admin = KioskDeviceAdminReceiver.getComponentName(this)
            try {
                dpm.setLockTaskPackages(admin, arrayOf(packageName))
            } catch (_: Exception) {}
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                try {
                    dpm.setLockTaskFeatures(admin, DevicePolicyManager.LOCK_TASK_FEATURE_NONE)
                } catch (_: Exception) {}
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                try {
                    dpm.setStatusBarDisabled(admin, true)
                } catch (_: Exception) {}
                try {
                    dpm.setKeyguardDisabled(admin, true)
                } catch (_: Exception) {}
            }
        }

        var started = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            try {
                startLockTask()
                started = true
            } catch (_: Exception) {
                started = false
            }
        }

        runOnUiThread { applyImmersiveSystemUi(true) }

        return mapOf(
            "started" to started,
            "mode" to if (isDeviceOwner) "device_owner" else "screen_pinning",
            "lockTaskModeState" to getLockTaskModeState()
        )
    }

    private fun stopKioskMode(): Boolean {
        val prefs = getSharedPreferences(KIOSK_PREFS, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(KEY_DEDICATED_MODE, false).apply()

        val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
        if (dpm?.isDeviceOwnerApp(packageName) == true) {
            val admin = KioskDeviceAdminReceiver.getComponentName(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                try {
                    dpm.setStatusBarDisabled(admin, false)
                } catch (_: Exception) {}
                try {
                    dpm.setKeyguardDisabled(admin, false)
                } catch (_: Exception) {}
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            try {
                stopLockTask()
            } catch (_: Exception) {}
        }

        runOnUiThread { applyImmersiveSystemUi(false) }
        return true
    }

    @Suppress("DEPRECATION")
    private fun applyImmersiveSystemUi(enabled: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val controller = window.insetsController ?: return
            if (enabled) {
                controller.hide(WindowInsets.Type.systemBars())
                controller.systemBarsBehavior =
                    WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            } else {
                controller.show(WindowInsets.Type.systemBars())
            }
        } else {
            window.decorView.systemUiVisibility = if (enabled) {
                (View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    or View.SYSTEM_UI_FLAG_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN)
            } else {
                View.SYSTEM_UI_FLAG_VISIBLE
            }
        }
    }

    override fun onInit(status: Int) {
        if (status == TextToSpeech.SUCCESS) {
            isTtsInitialized = true
            tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {
                    runOnUiThread {
                        methodChannel?.invokeMethod("onUtteranceStart", utteranceId)
                    }
                }
                override fun onDone(utteranceId: String?) {
                    runOnUiThread {
                        methodChannel?.invokeMethod("onUtteranceDone", utteranceId)
                    }
                }
                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) {
                    runOnUiThread {
                        methodChannel?.invokeMethod("onUtteranceError", utteranceId)
                    }
                }
            })
        }
    }

    private fun localeFor(lang: String): Pair<Locale, String> = when (lang) {
        "en" -> Pair(englishLocale, "en")
        "om" -> Pair(oromoLocale, "om")
        "ti" -> Pair(tigrignaLocale, "ti")
        else -> Pair(amharicLocale, "am")
    }

    private fun getLanguageStatus(lang: String): String {
        if (!isTtsInitialized || tts == null) {
            return "not_initialized"
        }
        val (locale, langCode) = localeFor(lang)
        val langResult = tts!!.isLanguageAvailable(locale)
        if (langResult < TextToSpeech.LANG_AVAILABLE) {
            return if (langResult == TextToSpeech.LANG_MISSING_DATA) "missing_data" else "not_supported"
        }

        // Verify offline voice on API 21+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            try {
                val voices = tts!!.voices
                if (voices != null) {
                    val offlineVoice = voices.find { voice ->
                        voice.locale.language == langCode && !voice.isNetworkConnectionRequired
                    }
                    if (offlineVoice != null) {
                        return "available"
                    }
                    val anyVoice = voices.find { it.locale.language == langCode }
                    if (anyVoice != null) {
                        return "network_required"
                    }
                }
            } catch (_: Exception) {}
        }

        return if (langResult >= TextToSpeech.LANG_AVAILABLE) "available" else "not_supported"
    }

    private fun speakText(text: String, utteranceId: String, lang: String): Boolean {
        if (!isTtsInitialized || tts == null) return false
        val status = getLanguageStatus(lang)
        if (status != "available") {
            return false
        }
        val (locale, _) = localeFor(lang)
        tts!!.language = locale
        tts!!.setSpeechRate(0.92f)
        tts!!.setPitch(1.0f)

        val maxLen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.JELLY_BEAN_MR2) {
            TextToSpeech.getMaxSpeechInputLength().coerceAtLeast(500)
        } else {
            3900
        }
        val chunks = splitAtSentenceBoundaries(text, maxLen)
        var overallSuccess = true
        for (idx in chunks.indices) {
            val queueMode = if (idx == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
            val chunkUttId = if (idx == chunks.lastIndex) utteranceId else "${utteranceId}_$idx"
            val res = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                tts!!.speak(chunks[idx], queueMode, null, chunkUttId)
            } else {
                @Suppress("DEPRECATION")
                val params = HashMap<String, String>()
                params[TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID] = chunkUttId
                tts!!.speak(chunks[idx], queueMode, params)
            }
            if (res != TextToSpeech.SUCCESS) {
                overallSuccess = false
                break
            }
        }
        return overallSuccess
    }

    private fun splitAtSentenceBoundaries(text: String, maxLen: Int): List<String> {
        if (text.length <= maxLen) return listOf(text)
        val sentences = text.split(Regex("(?<=[.!?።])\\s+|\\n+")).filter { it.isNotBlank() }
        val out = mutableListOf<String>()
        var current = StringBuilder()
        for (s in sentences) {
            if (current.isNotEmpty() && current.length + 1 + s.length > maxLen) {
                out.add(current.toString().trim())
                current = StringBuilder(s)
            } else {
                if (current.isNotEmpty()) current.append(' ')
                current.append(s)
            }
        }
        if (current.isNotEmpty()) out.add(current.toString().trim())
        return if (out.isEmpty()) listOf(text) else out
    }

    private fun installTtsData() {
        // Opens the system voice-data installer, so a missing voice pack can be installed.
        try {
            val intent = Intent("android.speech.tts.engine.INSTALL_TTS_DATA")
            intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK
            startActivity(intent)
        } catch (_: Exception) {
            openTtsSettings()
        }
    }

    private fun openTtsSettings() {
        try {
            val intent = Intent("com.android.settings.TTS_SETTINGS")
            intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK
            startActivity(intent)
        } catch (_: Exception) {
            try {
                val intent = Intent(Settings.ACTION_SETTINGS)
                intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK
                startActivity(intent)
            } catch (_: Exception) {}
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_PICK_AUDIO) {
            val callback = pendingAudioPickResult
            pendingAudioPickResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri: Uri = data.data!!
                try {
                    val dest = File(cacheDir, "imported_audio_${System.currentTimeMillis()}.m4a")
                    contentResolver.openInputStream(uri)?.use { input ->
                        dest.outputStream().use { output ->
                            input.copyTo(output)
                        }
                    }
                    callback?.success(dest.absolutePath)
                } catch (_: Exception) {
                    callback?.success(null)
                }
            } else {
                callback?.success(null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        tts?.stop()
        tts?.shutdown()
        super.onDestroy()
    }
}
