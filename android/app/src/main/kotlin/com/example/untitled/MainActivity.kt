package com.example.untitled

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugins.GeneratedPluginRegistrant
import io.flutter.plugin.common.MethodChannel
import android.os.Bundle
import android.util.Log
import android.os.Handler
import android.os.Looper
import android.content.Intent
import android.net.Uri
import android.content.pm.PackageManager

class MainActivity : FlutterFragmentActivity() {
    private var sahhaChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Log.d("MainActivity", "configureFlutterEngine called")
        GeneratedPluginRegistrant.registerWith(flutterEngine)
        // Create MethodChannel for communicating with Dart. Keep reference for resume calls.
        try {
            sahhaChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.untitled/sahha")
            Log.d("MainActivity", "Created sahha MethodChannel")
            // Handle calls from Dart (e.g., open Health Connect)
            sahhaChannel?.setMethodCallHandler { call, result ->
                when (call.method) {
                    "openHealthConnect" -> {
                        val pkg = "com.google.android.apps.healthdata"
                        try {
                            val pm: PackageManager = this.packageManager
                            val launch = pm.getLaunchIntentForPackage(pkg)
                            if (launch != null) {
                                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(launch)
                                result.success(true)
                            } else {
                                // Open Play Store to install Health Connect
                                val play = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg"))
                                play.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                try {
                                    startActivity(play)
                                    result.success(true)
                                } catch (e: Exception) {
                                    // fallback to web
                                    val web = Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$pkg"))
                                    web.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    startActivity(web)
                                    result.success(true)
                                }
                            }
                        } catch (e: Exception) {
                            Log.w("MainActivity", "openHealthConnect failed", e)
                            result.error("open_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "Failed to create MethodChannel", e)
        }
    }

    override fun onResume() {
        super.onResume()
        Log.d("MainActivity", "onResume called - scheduling ensureInit")
        // Notify Dart that Activity is resumed and ready; Dart will init Sahha if needed.
        // Delay the invoke slightly so the Dart side has time to set the handler.
        try {
            Handler(Looper.getMainLooper()).postDelayed({
                Log.d("MainActivity", "Invoking ensureInit on Dart side (delayed)")
                try {
                    sahhaChannel?.invokeMethod("ensureInit", null)
                    Log.d("MainActivity", "ensureInit invoked")
                } catch (e: Exception) {
                    Log.w("MainActivity", "Failed to invoke ensureInit on Dart side (delayed)", e)
                }
            }, 500)
        } catch (e: Exception) {
            Log.w("MainActivity", "Failed to schedule ensureInit invoke", e)
        }
    }
}