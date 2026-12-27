package com.karthik.gamenest

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var beatEchoAudio: BeatEchoAudio? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
        PlayReminderReceiver.scheduleBoth(this, keepExisting = true)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "gamenest_general",
                "GameNest Updates",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Game updates, offers, and important GameNest notifications"
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        beatEchoAudio = BeatEchoAudio(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gamenest/pictures")
            .setMethodCallHandler { call, result ->
                if (call.method == "directory") {
                    result.success(noBackupFilesDir.absolutePath)
                } else {
                    result.notImplemented()
                }
            }
        val networks = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gamenest/connectivity")
            .setMethodCallHandler { call, result ->
                if (call.method == "hasInternet") {
                    val network = networks.getNetworkCapabilities(networks.activeNetwork)
                    result.success(network?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true &&
                        network.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED))
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onPause() {
        beatEchoAudio?.stop()
        super.onPause()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        beatEchoAudio?.dispose()
        beatEchoAudio = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
