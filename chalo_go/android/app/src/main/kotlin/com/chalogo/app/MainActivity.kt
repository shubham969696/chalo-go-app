package com.chalogo.app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val sosChannel = "com.chalogo.app/sos"
    private var toneGen: ToneGenerator? = null
    private var ringPlayer: MediaPlayer? = null
    private var sirenHandler: Handler? = null
    private var sirenRunnable: Runnable? = null
    private var sirenHigh = true
    private var isSirenPlaying = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, sosChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startSiren" -> {
                        startSirenAndVibrate()
                        result.success(true)
                    }
                    "stopSiren" -> {
                        stopSirenAndVibrate()
                        result.success(true)
                    }
                    "startRingtone" -> {
                        startInAppRingtone()
                        result.success(true)
                    }
                    "stopRingtone" -> {
                        stopInAppRingtone()
                        result.success(true)
                    }
                    "callNumber" -> {
                        val number = call.argument<String>("number") ?: "112"
                        val placedDirect = placeEmergencyCall(number)
                        result.success(placedDirect)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun getVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun startSirenAndVibrate() {
        stopSirenAndVibrate()
        isSirenPlaying = true

        // 1. Strong continuous emergency vibration pattern
        try {
            val v = getVibrator()
            val pattern = longArrayOf(0, 650, 180, 650, 180)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                v?.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                v?.vibrate(pattern, 0)
            }
        } catch (_: Exception) {}

        // 2. Loud alternating alarm siren tone on STREAM_ALARM
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            am?.let {
                val maxVol = it.getStreamMaxVolume(AudioManager.STREAM_ALARM)
                it.setStreamVolume(AudioManager.STREAM_ALARM, maxVol, 0)
            }
            toneGen = ToneGenerator(AudioManager.STREAM_ALARM, 100)
            sirenHandler = Handler(Looper.getMainLooper())
            sirenRunnable = object : Runnable {
                override fun run() {
                    if (!isSirenPlaying) return
                    try {
                        val tone = if (sirenHigh) ToneGenerator.TONE_CDMA_EMERGENCY_RINGBACK else ToneGenerator.TONE_SUP_ERROR
                        toneGen?.startTone(tone, 420)
                        sirenHigh = !sirenHigh
                    } catch (_: Exception) {}
                    sirenHandler?.postDelayed(this, 450)
                }
            }
            sirenHandler?.post(sirenRunnable!!)
        } catch (_: Exception) {}
    }

    private fun stopSirenAndVibrate() {
        isSirenPlaying = false
        try {
            sirenRunnable?.let { sirenHandler?.removeCallbacks(it) }
            sirenHandler = null
            sirenRunnable = null
        } catch (_: Exception) {}
        try {
            toneGen?.stopTone()
            toneGen?.release()
            toneGen = null
        } catch (_: Exception) {}
        try {
            getVibrator()?.cancel()
        } catch (_: Exception) {}
    }

    private fun placeEmergencyCall(number: String): Boolean {
        val uri = Uri.parse("tel:$number")
        val hasPerm = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.CALL_PHONE
        ) == PackageManager.PERMISSION_GRANTED
        return try {
            val intent = Intent(if (hasPerm) Intent.ACTION_CALL else Intent.ACTION_DIAL, uri)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            hasPerm
        } catch (_: Exception) {
            try {
                val dial = Intent(Intent.ACTION_DIAL, uri)
                dial.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(dial)
            } catch (_: Exception) {}
            false
        }
    }

    private fun startInAppRingtone() {
        stopInAppRingtone()
        try {
            val resId = resources.getIdentifier("chalogo_ringtone", "raw", packageName)
            if (resId != 0) {
                ringPlayer = MediaPlayer.create(this, resId)?.apply {
                    isLooping = true
                    start()
                }
            }
        } catch (_: Exception) {}
    }

    private fun stopInAppRingtone() {
        try {
            ringPlayer?.stop()
            ringPlayer?.release()
            ringPlayer = null
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        stopSirenAndVibrate()
        stopInAppRingtone()
        super.onDestroy()
    }
}
