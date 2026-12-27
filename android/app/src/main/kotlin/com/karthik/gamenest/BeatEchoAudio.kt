package com.karthik.gamenest

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Short pad effects on the media stream, independent of Android touch sounds. */
class BeatEchoAudio(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "gamenest/beat_echo")
    private val rates = floatArrayOf(0.72f, 0.95f, 1.24f, 1.62f)
    private var pool: SoundPool? = null
    private var sample = 0
    private var stream = 0
    private var pendingPad: Int? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "prepare" -> prepare()
                "play" -> {
                    val pad = call.arguments as? Int
                    if (pad == null || pad !in rates.indices) {
                        result.error("invalid_pad", "Unknown Beat Echo pad", null)
                        return@setMethodCallHandler
                    }
                    play(pad)
                }
                "stop" -> stop()
                "release" -> release()
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            result.success(null)
        }
    }

    private fun prepare() {
        if (pool != null) return
        val sounds = SoundPool.Builder()
            .setMaxStreams(1)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .build()
        pool = sounds
        sounds.setOnLoadCompleteListener { loaded, id, status ->
            if (loaded !== pool) return@setOnLoadCompleteListener
            if (status != 0) {
                Log.w("BeatEcho", "Could not load pad sound ($status)")
                release()
                return@setOnLoadCompleteListener
            }
            sample = id
            pendingPad?.let { play(it) }
            pendingPad = null
        }
        if (sounds.load(context, R.raw.beat_echo_pad, 1) == 0) {
            release()
            error("Could not open the Beat Echo sound")
        }
    }

    private fun play(pad: Int) {
        prepare()
        if (sample == 0) {
            // Hold the first cue if the device is still decoding the sample.
            pendingPad = pad
            return
        }
        stream = pool!!.play(sample, 1f, 1f, 1, 0, rates[pad])
    }

    fun stop() {
        pendingPad = null
        if (stream != 0) pool?.stop(stream)
        stream = 0
    }

    private fun release() {
        stop()
        pool?.release()
        pool = null
        sample = 0
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        release()
    }
}
