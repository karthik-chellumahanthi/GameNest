package com.karthik.gamenest

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
}
