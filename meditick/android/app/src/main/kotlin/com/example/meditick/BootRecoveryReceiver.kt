package com.example.meditick

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class BootRecoveryReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED &&
            action != "android.intent.action.QUICKBOOT_POWERON" &&
            action != "com.htc.intent.action.QUICKBOOT_POWERON"
        ) {
            return
        }

        val appContext = context.applicationContext
        val pendingResult = goAsync()
        val mainHandler = Handler(Looper.getMainLooper())

        mainHandler.post {
            var engine: FlutterEngine? = null
            var finished = false

            fun complete() {
                if (finished) return
                finished = true
                engine?.destroy()
                engine = null
                pendingResult.finish()
            }

            // Safety timeout to prevent BroadcastReceiver ANR.
            mainHandler.postDelayed({ complete() }, 15_000L)

            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(appContext)
                loader.ensureInitializationComplete(appContext, null)

                val flutterEngine = FlutterEngine(appContext)
                engine = flutterEngine

                MethodChannel(
                    flutterEngine.dartExecutor.binaryMessenger,
                    "com.example.meditick/boot"
                ).setMethodCallHandler { call, result ->
                    if (call.method == "reconcileComplete") {
                        result.success(null)
                        complete()
                    } else {
                        result.notImplemented()
                    }
                }

                val entrypoint = DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:meditick/services/boot_recovery.dart",
                    "onBootReconcileEntrypoint"
                )
                flutterEngine.dartExecutor.executeDartEntrypoint(entrypoint)
            } catch (_: Throwable) {
                complete()
            }
        }
    }
}
