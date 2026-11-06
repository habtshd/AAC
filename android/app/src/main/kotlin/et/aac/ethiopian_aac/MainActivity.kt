package et.aac.ethiopian_aac

import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterActivity(), TextToSpeech.OnInitListener {
    private val CHANNEL = "et.aac/tts"
    private var tts: TextToSpeech? = null
    private var isTtsInitialized = false
    private var methodChannel: MethodChannel? = null
    private val amharicLocale = Locale("am", "ET")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tts = TextToSpeech(this, this)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkAmharicStatus" -> {
                    result.success(getAmharicStatus())
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    val utteranceId = call.argument<String>("utteranceId") ?: "utt_${System.currentTimeMillis()}"
                    result.success(speakAmharic(text, utteranceId))
                }
                "stop" -> {
                    tts?.stop()
                    result.success(true)
                }
                "openTtsSettings" -> {
                    openTtsSettings()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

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
                else -> result.notImplemented()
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

    private fun getAmharicStatus(): String {
        if (!isTtsInitialized || tts == null) {
            return "not_initialized"
        }
        val langResult = tts!!.isLanguageAvailable(amharicLocale)
        if (langResult < TextToSpeech.LANG_AVAILABLE) {
            return if (langResult == TextToSpeech.LANG_MISSING_DATA) "missing_data" else "not_supported"
        }

        // Verify offline voice on API 21+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            try {
                val voices = tts!!.voices
                if (voices != null) {
                    val amharicOfflineVoice = voices.find { voice ->
                        voice.locale.language == "am" && !voice.isNetworkConnectionRequired
                    }
                    if (amharicOfflineVoice != null) {
                        return "available"
                    }
                    val amharicAnyVoice = voices.find { it.locale.language == "am" }
                    if (amharicAnyVoice != null) {
                        return "network_required"
                    }
                }
            } catch (_: Exception) {}
        }

        return if (langResult >= TextToSpeech.LANG_AVAILABLE) "available" else "not_supported"
    }

    private fun speakAmharic(text: String, utteranceId: String): Boolean {
        if (!isTtsInitialized || tts == null) return false
        val status = getAmharicStatus()
        if (status != "available") {
            // Strict enforcement: Never speak Amharic text with a non-Amharic voice
            return false
        }
        tts!!.language = amharicLocale
        val res = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            tts!!.speak(text, TextToSpeech.QUEUE_FLUSH, null, utteranceId)
        } else {
            @Suppress("DEPRECATION")
            val params = HashMap<String, String>()
            params[TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID] = utteranceId
            tts!!.speak(text, TextToSpeech.QUEUE_FLUSH, params)
        }
        return res == TextToSpeech.SUCCESS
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

    override fun onDestroy() {
        tts?.stop()
        tts?.shutdown()
        super.onDestroy()
    }
}
