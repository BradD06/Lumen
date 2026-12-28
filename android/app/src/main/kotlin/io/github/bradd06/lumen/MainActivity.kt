package io.github.bradd06.lumen

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// AudioServiceActivity: книга играет в фоне, с экрана блокировки и из шторки.
class MainActivity : AudioServiceActivity() {
    /** Какую иконку поставить, когда приложение свернут; null — менять не просили. */
    private var lightIcon: Boolean? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // После поворота или восстановления то же нажатие второй раз не выполняем.
        if (savedInstanceState == null) WidgetLink.opened(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        WidgetLink.opened(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        WidgetLink.attach(this, flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumen/icon")
            .setMethodCallHandler { call, result ->
                if (call.method == "set") {
                    lightIcon = call.arguments as? Boolean
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
    }

    // Смена значка у открытого приложения на части телефонов закрывает его, поэтому только здесь.
    override fun onStop() {
        super.onStop()
        val light = lightIcon ?: return
        // Сначала включить новый значок, потом выключить старый: без значка приложение не остаётся.
        turn(if (light) "IconLight" else "IconDark", true)
        turn(if (light) "IconDark" else "IconLight", false)
    }

    private fun turn(name: String, on: Boolean) {
        val icon = ComponentName(this, "io.github.bradd06.lumen.$name")
        val state =
            if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        if (packageManager.getComponentEnabledSetting(icon) != state) {
            packageManager.setComponentEnabledSetting(icon, state, PackageManager.DONT_KILL_APP)
        }
    }
}
