package com.enableworkplus.enablework_plus

import android.media.AudioManager
import android.media.MediaPlayer
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import io.flutter.plugin.common.EventChannel
import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.SpeechRecognizer
import android.content.Intent
import android.speech.RecognizerIntent
import android.speech.tts.TextToSpeech
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterActivity() {
    private var successPlayer: MediaPlayer? = null
    private var successResult: MethodChannel.Result? = null

    private fun finishSuccessSound() {
        successPlayer?.release()
        successPlayer = null
        successResult?.success(null)
        successResult = null
    }

    private fun playSuccessSound(result: MethodChannel.Result) {
        val audio = getSystemService(AUDIO_SERVICE) as AudioManager
        val effectsEnabled = android.provider.Settings.System.getInt(contentResolver,
            android.provider.Settings.System.SOUND_EFFECTS_ENABLED, 1) != 0
        if (!hasWindowFocus() || successPlayer != null || !effectsEnabled ||
            audio.ringerMode != AudioManager.RINGER_MODE_NORMAL ||
            audio.getStreamVolume(AudioManager.STREAM_SYSTEM) == 0) {
            result.success(null)
            return
        }
        successResult = result
        try {
            val attributes = android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            successPlayer = MediaPlayer.create(this, R.raw.application_sparkle, attributes, 0)
            val player = successPlayer
            if (player == null) { finishSuccessSound(); return }
            player.setOnCompletionListener { finishSuccessSound() }
            player.setOnErrorListener { _, _, _ -> finishSuccessSound(); true }
            player.start()
        } catch (_: RuntimeException) {
            finishSuccessSound()
        }
    }

    private var welcomePlayer: MediaPlayer? = null
    private var connectivityCallback: ConnectivityManager.NetworkCallback? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var deferredOfflineReport: Runnable? = null
    private val connectivity get() = getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val audio = getSystemService(AUDIO_SERVICE) as AudioManager
        if (savedInstanceState == null && audio.ringerMode == AudioManager.RINGER_MODE_NORMAL &&
            audio.getStreamVolume(AudioManager.STREAM_MUSIC) > 0) {
            welcomePlayer = MediaPlayer.create(this, R.raw.enablework_welcome)
            welcomePlayer?.setOnCompletionListener {
                it.release()
                welcomePlayer = null
            }
            welcomePlayer?.start()
        }
    }

    private fun online(): Boolean {
        val caps = connectivity.getNetworkCapabilities(connectivity.activeNetwork)
        return caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
    }

    private fun unsubscribe() {
        connectivityCallback?.let { connectivity.unregisterNetworkCallback(it) }
        connectivityCallback = null
        deferredOfflineReport?.let { mainHandler.removeCallbacks(it) }
        deferredOfflineReport = null
    }

    private fun reportConnectivity(
        events: EventChannel.EventSink,
        callback: ConnectivityManager.NetworkCallback,
    ) = runOnUiThread {
        deferredOfflineReport?.let { mainHandler.removeCallbacks(it) }
        deferredOfflineReport = null
        if (connectivityCallback !== callback) return@runOnUiThread
        if (online()) {
            events.success(true)
            return@runOnUiThread
        }
        // Android can briefly report an unvalidated network while the app is
        // returning from the background. Recheck before covering the app.
        val retry = Runnable {
            if (connectivityCallback === callback) events.success(online())
        }
        deferredOfflineReport = retry
        mainHandler.postDelayed(retry, 800)
    }
    private var textToSpeech: TextToSpeech? = null

    private var voiceResult: MethodChannel.Result? = null
    private val voiceRequest = 7132
    private var recognizer: SpeechRecognizer? = null
    private lateinit var voiceChannel: MethodChannel
    private var voiceId: Int? = null
    private var permissionPending = false
    private var processing = false
    private var timeout: Runnable? = null

    private fun state(phase: String, text: String? = null) {
        voiceChannel.invokeMethod("state", mapOf("id" to voiceId, "phase" to phase, "text" to text))
    }

    private fun armTimeout(delay: Long, message: String, code: String = "VOICE_INPUT") {
        timeout?.let(mainHandler::removeCallbacks)
        timeout = Runnable { finishListening(error = message, code = code) }
            .also { mainHandler.postDelayed(it, delay) }
    }

    private fun processSpeech() {
        if (processing) return
        processing = true
        state("processing")
        armTimeout(10000, "Recognition took too long. Try again.")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "enablework_plus/application_feedback")
            .setMethodCallHandler { call, result ->
                if (call.method == "playSuccess") playSuccessSound(result) else result.notImplemented()
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "enablework_plus/connectivity")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    unsubscribe()
                    val callback = object : ConnectivityManager.NetworkCallback() {
                        private fun report() = reportConnectivity(events, this)
                        override fun onAvailable(network: Network) = report()
                        override fun onLost(network: Network) = report()
                        override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) = report()
                    }
                    connectivityCallback = callback
                    connectivity.registerDefaultNetworkCallback(callback)
                    reportConnectivity(events, callback)
                }
                override fun onCancel(arguments: Any?) = unsubscribe()
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "enablework_plus/network_status")
            .setMethodCallHandler { call, result ->
                if (call.method == "isOnline") result.success(online())
                else result.notImplemented()
            }
        voiceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "enablework_plus/voice_search")
        voiceChannel.setMethodCallHandler { call, result ->
            val id = call.argument<Int>("id")
            when (call.method) {
                "listen" -> {
                    if (voiceResult != null || permissionPending) {
                        result.error("BUSY", "Another voice session is open. Try again.", null)
                    } else {
                        voiceId = id
                        voiceResult = result
                        waitBeforeListening = call.argument<Boolean>("screenDelayElapsed") != true
                        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                            prepareListening()
                        } else {
                            permissionPending = true
                            state("permission")
                            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), voiceRequest)
                        }
                    }
                }
                "cancel" -> {
                    if (voiceId == id) finishListening()
                    result.success(null)
                }
                "finish" -> {
                    if (voiceId == id && recognizer != null && !processing) {
                        processSpeech()
                        recognizer?.stopListening()
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        textToSpeech = TextToSpeech(this) { status ->
            if (status == TextToSpeech.SUCCESS) {
                textToSpeech?.language = Locale("en", "PH")
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "enablework_plus/tts")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSpeaking" -> result.success(textToSpeech?.isSpeaking == true)
                    "speak" -> {
                        val text = call.argument<String>("text").orEmpty()
                        if (text.isBlank()) {
                            result.error("EMPTY_TEXT", "Nothing to read aloud", null)
                        } else {
                            val engine = textToSpeech
                            val requested = call.argument<String>("language") ?: "en-PH"
                            if (engine != null && engine.setLanguage(Locale.forLanguageTag(requested)) < 0) {
                                engine.language = Locale.getDefault()
                            }
                            if (engine != null && text.chunked(TextToSpeech.getMaxSpeechInputLength()).withIndex().all { (i, part) ->
                                engine.speak(part, if (i == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD, null, "enablework-$i") == TextToSpeech.SUCCESS
                            }) {
                                result.success(null)
                            } else {
                                result.error("UNAVAILABLE", "Speech output unavailable", null)
                            }
                        }
                    }
                    "speakSequence" -> {
                        val messages = call.argument<List<String>>("messages")
                            ?.map { it.trim() }
                            ?.filter { it.isNotEmpty() }
                            .orEmpty()
                        val engine = textToSpeech
                        if (messages.isEmpty()) {
                            result.error("EMPTY_TEXT", "Nothing to read aloud", null)
                        } else if (engine == null) {
                            result.error("UNAVAILABLE", "Speech output unavailable", null)
                        } else {
                            val requested = call.argument<String>("language") ?: "en-PH"
                            if (engine.setLanguage(Locale.forLanguageTag(requested)) < 0) {
                                engine.language = Locale.getDefault()
                            }
                            engine.stop()
                            var queued = true
                            var utterance = 0
                            for (message in messages) {
                                for (part in message.chunked(TextToSpeech.getMaxSpeechInputLength())) {
                                    val queueMode = if (utterance == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
                                    if (engine.speak(part, queueMode, null, "enablework-sequence-$utterance") != TextToSpeech.SUCCESS) {
                                        queued = false
                                        break
                                    }
                                    utterance++
                                }
                                if (!queued) break
                            }
                            if (queued) result.success(null)
                            else result.error("UNAVAILABLE", "Speech output unavailable", null)
                        }
                    }
                    "stop" -> {
                        textToSpeech?.stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != voiceRequest) return
        permissionPending = false
        if (voiceResult == null) return
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) prepareListening()
        else finishListening(error = "Microphone access is off. Allow it in Android app settings, or continue using touch.")
    }

    private var waitBeforeListening = false
    private var scheduledStart: Runnable? = null

    private fun prepareListening() {
        if (waitBeforeListening) state("waiting")
        scheduledStart = object : Runnable {
            override fun run() {
                if (voiceResult == null) return
                if (textToSpeech?.isSpeaking == true) mainHandler.postDelayed(this, 250)
                else beginListening()
            }
        }.also { mainHandler.postDelayed(it, if (waitBeforeListening) 5000L else 0L) }
    }

    private fun completeRecognition(words: String) {
        if (words.isNotBlank()) finishListening(words)
        else finishListening(error = "No words were recognized. Try again or use touch.", code = "NO_SPEECH")
    }

    private fun beginListening() {
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            finishListening(error = "Voice recognition unavailable")
            return
        }
        try {
            val engine = SpeechRecognizer.createSpeechRecognizer(this)
            recognizer = engine
            state("starting")
            armTimeout(12000, "The microphone did not start. Try again.")
            var partial = ""
            fun transcript(bundle: Bundle?) = bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                ?.firstOrNull { it.isNotBlank() }?.trim().orEmpty()
            engine.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {
                    if (recognizer !== engine || processing) return
                    state("listening")
                    armTimeout(15000, "No speech was detected. Try again.", "NO_SPEECH")
                }
                override fun onBeginningOfSpeech() {
                    if (recognizer !== engine || processing) return
                    state("speech")
                    armTimeout(45000, "Voice input timed out. Please try a shorter command.")
                }
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() {
                    if (recognizer === engine) processSpeech()
                }
                override fun onPartialResults(partialResults: Bundle?) {
                    if (recognizer !== engine) return
                    val words = transcript(partialResults)
                    if (words.isNotEmpty()) {
                        partial = words
                        state(if (processing) "processing" else "speech", words)
                    }
                }
                override fun onEvent(eventType: Int, params: Bundle?) {}
                override fun onError(error: Int) {
                    if (recognizer !== engine) return
                    android.util.Log.i("EnableWorkVoice", "Recognition error $error")
                    when (error) {
                        SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> completeRecognition(partial)
                        SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> finishListening(error = "Voice search could not connect. Check your internet and try again.")
                        else -> finishListening(error = "Voice recognition unavailable. Tap the microphone to retry.")
                    }
                }
                override fun onResults(results: Bundle?) {
                    if (recognizer === engine) completeRecognition(transcript(results).ifEmpty { partial })
                }
            })
            engine.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM))
        } catch (e: RuntimeException) {
            finishListening(error = "Voice input unavailable")
        }
    }

    private fun finishListening(words: String? = null, error: String? = null, code: String = "VOICE_INPUT") {
        scheduledStart?.let(mainHandler::removeCallbacks)
        scheduledStart = null
        val pending = voiceResult
        voiceResult = null
        val engine = recognizer
        recognizer = null
        timeout?.let(mainHandler::removeCallbacks)
        timeout = null
        voiceId = null
        processing = false
        engine?.cancel()
        engine?.destroy()
        if (error == null) pending?.success(words) else pending?.error(code, error, null)
    }

    override fun onStop() {
        if (!permissionPending) finishListening()
        textToSpeech?.stop()
        super.onStop()
    }

    override fun onDestroy() {
        unsubscribe()
        finishSuccessSound()
        welcomePlayer?.release()
        welcomePlayer = null
        finishListening()
        textToSpeech?.stop()
        textToSpeech?.shutdown()
        textToSpeech = null
        super.onDestroy()
    }
}
