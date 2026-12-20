package com.pandorax.pandorax_auto_touch

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Intent
import android.os.Build
import android.net.Uri
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.pandorax.auto_touch/automation"
    }

    override fun onResume() {
        super.onResume()
        TouchAutomationAccessibilityService.instance?.onHostActivityResumed()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "permissionStatus" -> result.success(
                            mapOf(
                                "overlay" to hasOverlayPermission(),
                                "accessibility" to isAccessibilityServiceEnabled(),
                            ),
                        )
                        "automationRunning" -> result.success(
                            TouchAutomationAccessibilityService.instance
                                ?.automationRunning ?: false,
                        )
                        "openOverlaySettings" -> {
                            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                                result.error(
                                    "OVERLAY_PERMISSION_UNSUPPORTED",
                                    "This Android version does not require overlay permission.",
                                    null,
                                )
                                return@setMethodCallHandler
                            }
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                            result.success(null)
                        }
                        "openAccessibilitySettings" -> {
                            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                            result.success(null)
                        }
                        "listApps" -> result.success(listLaunchableApps())
                        "consumeCapturedTapPoints" -> {
                            val profileId = (call.argument<Number>("profileId")?.toLong())
                                ?: throw IllegalArgumentException("Missing profile ID.")
                            val preferences = getSharedPreferences(
                                TouchAutomationAccessibilityService.PREFERENCES_NAME,
                                MODE_PRIVATE,
                            )
                            val key =
                                "${TouchAutomationAccessibilityService.CAPTURED_POINTS_KEY_PREFIX}$profileId"
                            val captured = preferences.getString(key, "[]") ?: "[]"
                            preferences.edit().remove(key).apply()
                            result.success(org.json.JSONArray(captured).let { array ->
                                List(array.length()) { index ->
                                    val point = array.getJSONObject(index)
                                    mapOf(
                                        "x" to point.getDouble("x"),
                                        "y" to point.getDouble("y"),
                                    )
                                }
                            })
                        }
                        "startAutomation" -> startAutomation(call.arguments, result)
                        "updateTapPoints" -> {
                            val profileId = call.argument<Number>("profileId")?.toLong()
                                ?: throw IllegalArgumentException("Missing profile ID.")
                            val points = call.argument<List<Map<String, Any?>>>("tapPoints")
                                ?: throw IllegalArgumentException("Missing tap points.")
                            TouchAutomationAccessibilityService.instance
                                ?.updateTapPoints(profileId, points)
                            result.success(null)
                        }
                        "stopAutomation" -> {
                            TouchAutomationAccessibilityService.instance
                                ?.stopAutomation("Stopped by user")
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error(
                        "NATIVE_ERROR",
                        error.localizedMessage ?: error.javaClass.simpleName,
                        null,
                    )
                }
            }
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        val manager = getSystemService(ACCESSIBILITY_SERVICE) as AccessibilityManager
        return manager.getEnabledAccessibilityServiceList(
            AccessibilityServiceInfo.FEEDBACK_ALL_MASK,
        ).any { info ->
            info.resolveInfo.serviceInfo.packageName == packageName &&
                info.resolveInfo.serviceInfo.name.endsWith(
                    TouchAutomationAccessibilityService::class.java.simpleName,
                )
        }
    }

    private fun hasOverlayPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)

    private fun listLaunchableApps(): List<Map<String, String>> {
        val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return packageManager.queryIntentActivities(launcherIntent, 0)
            .mapNotNull { resolveInfo ->
                val appPackage = resolveInfo.activityInfo.packageName
                if (appPackage == packageName) return@mapNotNull null
                mapOf(
                    "packageName" to appPackage,
                    "label" to resolveInfo.loadLabel(packageManager).toString(),
                )
            }
            .distinctBy { it["packageName"] }
            .sortedBy { it["label"]?.lowercase() }
    }

    @Suppress("UNCHECKED_CAST")
    private fun startAutomation(arguments: Any?, result: MethodChannel.Result) {
        if (!hasOverlayPermission()) {
            result.error("OVERLAY_PERMISSION_REQUIRED", "Enable display over other apps first.", null)
            return
        }
        if (!isAccessibilityServiceEnabled()) {
            result.error("ACCESSIBILITY_REQUIRED", "Enable the PandoraX accessibility service first.", null)
            return
        }
        val values = arguments as? Map<String, Any?>
            ?: throw IllegalArgumentException("Missing automation profile.")
        val service = TouchAutomationAccessibilityService.instance
        if (service == null) {
            result.error("SERVICE_UNAVAILABLE", "Android has not connected the accessibility service yet.", null)
            return
        }
        val points = values["tapPoints"] as? List<Map<String, Any?>> ?: emptyList()
        val gestures = values["gestures"] as? List<Map<String, Any?>> ?: emptyList()
        val mode = values["mode"] as? String ?: ""
        val targetPackage = values["targetPackageName"] as? String ?: ""
        val setupOnly = values["setupOnly"] as? Boolean ?: false
        if (mode == "gaming" && targetPackage.isBlank()) {
            result.error("TARGET_REQUIRED", "Choose an app to open before starting.", null)
            return
        }
        if (!setupOnly && points.isEmpty() && gestures.isEmpty()) {
            result.error("EMPTY_PROFILE", "Add a tap point or swipe gesture before starting.", null)
            return
        }
        val launchIntent = if (mode == "gaming") {
            packageManager.getLaunchIntentForPackage(targetPackage)
                ?: run {
                    result.error("TARGET_NOT_FOUND", "The selected app is not installed.", null)
                    return
                }
        } else {
            null
        }
        service.startAutomation(
            profileName = values["profileName"] as? String ?: "Auto Touch",
            profileId = (values["profileId"] as? Number)?.toLong() ?: 0L,
            automationMode = mode,
            targetPackageName = targetPackage,
            setupOnly = setupOnly,
            showFloatingShortcuts = values["showFloatingShortcuts"] as? Boolean ?: true,
            points = points,
            savedGestures = gestures,
        )
        if (launchIntent != null) {
            launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(launchIntent)
        }
        result.success(null)
    }
}
