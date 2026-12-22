package app.harbor.basestations

import android.app.UiModeManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // From a launcher shortcut. Flutter takes it once.
    private var shortcut: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A restored activity already acted on its intent.
        if (savedInstanceState == null) readShortcut(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readShortcut(intent)
    }

    private fun readShortcut(intent: Intent) {
        // Reopening from Recents replays the intent the app was started with.
        // Only the non-exported alias counts, so other apps can't switch stations through us.
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0 &&
            intent.component?.className == "$packageName.ShortcutActivity"
        ) {
            shortcut = intent.getStringExtra("switchAll")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "harbor/settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Once Nearby devices is denied, Android may stop asking, and only app settings can grant it.
                    "openAppSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ),
                        )
                        result.success(null)
                    }
                    // Android remembers this and uses it for the launch screen next time.
                    "setNightMode" -> {
                        val mode = when (call.arguments) {
                            "light" -> UiModeManager.MODE_NIGHT_NO
                            "dark" -> UiModeManager.MODE_NIGHT_YES
                            else -> UiModeManager.MODE_NIGHT_AUTO
                        }
                        getSystemService(UiModeManager::class.java).setApplicationNightMode(mode)
                        result.success(null)
                    }
                    "appVersion" -> result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                    "openUrl" -> try {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
                        result.success(null)
                    } catch (e: ActivityNotFoundException) {
                        result.error("noBrowser", e.message, null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "harbor/shortcuts")
            .setMethodCallHandler { call, result ->
                if (call.method == "takeShortcut") {
                    result.success(shortcut)
                    shortcut = null
                } else {
                    result.notImplemented()
                }
            }
    }
}
