package com.example.car_soul_flutter

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import com.google.android.gms.location.ActivityRecognition
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.car_soul_flutter/widget"
    private val PACKAGE_INFO_CHANNEL = "carsoul/package_info"
    private val ACTIVITY_CHANNEL = "com.example.car_soul_flutter/activity"
    private var widgetChannel: MethodChannel? = null
    private var mediaBridge: CarsoulMediaSessionBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val media = CarsoulMediaSessionBridge(applicationContext)
        mediaBridge = media
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CarsoulMediaSessionBridge.METHOD_CHANNEL,
        ).setMethodCallHandler(media)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CarsoulMediaSessionBridge.EVENT_CHANNEL,
        ).setStreamHandler(media)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PACKAGE_INFO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPackageInfo" -> {
                        try {
                            val pInfo = packageManager.getPackageInfo(packageName, 0)
                            val versionName = pInfo.versionName ?: ""
                            val versionCode = if (android.os.Build.VERSION.SDK_INT >= 28) {
                                pInfo.longVersionCode.toInt()
                            } else {
                                @Suppress("DEPRECATION")
                                pInfo.versionCode
                            }
                            result.success(
                                mapOf(
                                    "version" to versionName,
                                    "build" to versionCode,
                                ),
                            )
                        } catch (e: Exception) {
                            result.error("PKG_ERROR", e.message, null)
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("APK", "Нет файла обновления", null)
                        } else {
                            try {
                                ApkInstaller.install(this, path)
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("APK", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveWidgetData" -> {
                @Suppress("UNCHECKED_CAST")
                        val data = call.arguments as? Map<String, Any?>
                        if (data == null) {
                            result.error("ARG_ERROR", "No data", null)
                            return@setMethodCallHandler
                        }
                        saveWidgetData(applicationContext, data)
                        result.success(null)
                    }
                    "patchWidgetMessage" -> {
                        @Suppress("UNCHECKED_CAST")
                        val data = call.arguments as? Map<String, Any?>
                        if (data == null) {
                            result.error("ARG_ERROR", "No data", null)
                            return@setMethodCallHandler
                        }
                        patchWidgetMessage(applicationContext, data)
                        result.success(null)
                    }
                    "getPendingOpenTab" -> {
                        val prefs = applicationContext.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
                        val tab = prefs.getString("pendingOpenTab", null)
                        result.success(tab)
                    }
                    "clearPendingOpenTab" -> {
                        val prefs = applicationContext.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
                        prefs.edit().remove("pendingOpenTab").apply()
                    result.success(null)
                    }
                    "getPendingWidgetAction" -> {
                        val prefs = applicationContext.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
                        result.success(prefs.getString("pendingWidgetAction", null))
                    }
                    "clearPendingWidgetAction" -> {
                        val prefs = applicationContext.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
                        prefs.edit().remove("pendingWidgetAction").apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        activityChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ACTIVITY_CHANNEL,
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> startActivityRecognition(result)
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun startActivityRecognition(result: MethodChannel.Result) {
        val intent = Intent(this, CarActivityReceiver::class.java)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        val pending = PendingIntent.getBroadcast(this, 1201, intent, flags)
        ActivityRecognition.getClient(this)
            .requestActivityUpdates(40_000L, pending)
            .addOnSuccessListener { result.success(true) }
            .addOnFailureListener { error ->
                result.error("ACTIVITY", error.message, null)
            }
    }

    companion object {
        var activityChannel: MethodChannel? = null

        fun deliverActivity(type: String, confidence: Int) {
            activityChannel?.invokeMethod(
                "activity",
                mapOf("type" to type, "confidence" to confidence),
            )
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val tab = intent.getStringExtra("open_tab")
        if (!tab.isNullOrBlank()) {
            val prefs = applicationContext.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
            prefs.edit().putString("pendingOpenTab", tab).apply()
            widgetChannel?.invokeMethod("openTab", tab)
        }
        rememberWidgetAction(intent)
    }

    override fun onResume() {
        super.onResume()
        rememberWidgetAction(intent)
        val tab = intent?.getStringExtra("open_tab")
        if (!tab.isNullOrBlank()) {
            val prefs = applicationContext.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
            prefs.edit().putString("pendingOpenTab", tab).apply()
            widgetChannel?.invokeMethod("openTab", tab)
        }
    }

    private fun rememberWidgetAction(intent: android.content.Intent?) {
        val action = intent?.getStringExtra("widget_action")
        if (action.isNullOrBlank()) return
        val prefs = applicationContext.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
        prefs.edit().putString("pendingWidgetAction", action).apply()
        intent.removeExtra("widget_action")
        widgetChannel?.invokeMethod("widgetAction", action)
    }

    private fun saveWidgetData(context: Context, data: Map<String, Any?>) {
        val prefs: SharedPreferences =
            context.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
        prefs.edit().apply {
            putString("carName", data["carName"] as? String ?: "Car Soul")
            // Пробег + (если есть) километры за сегодня в одной строке — layout не меняем.
            val mileageLine = data["mileage"] as? String ?: "Пробег: — км"
            val kmToday = (data["kmToday"] as? String ?: "").trim()
            putString(
                "mileage",
                if (kmToday.isNotEmpty()) "$mileageLine · $kmToday" else mileageLine
            )
            putString("moodPhrase", data["moodPhrase"] as? String ?: "")
            // movementStatus — статус движения (едет/припаркован), если есть.
            // иначе используем statusText (сервисный статус ТО).
            putString(
                "status",
                data["movementStatus"] as? String
                    ?: (data["statusText"] as? String ?: (data["status"] as? String ?: "Статус: —"))
            )
            putString("recs", data["recs"] as? String ?: "Рекомендации: —")
            putString("lastMessage", data["lastMessage"] as? String ?: "Сообщение: —")
            putString("lastMessageLevel", data["lastMessageLevel"] as? String ?: "normal")
            putString("lastMessageCritical", data["lastMessageCritical"] as? String ?: "false")
            putString("criticalBanner", data["criticalBanner"] as? String ?: "")
            putString("oilStatus", data["oilStatus"] as? String ?: "")
            putString("voltage", data["voltage"] as? String ?: "")
            putString("address", data["address"] as? String ?: "")
            putString("avatarPath", data["avatarPath"] as? String)
            putString("avatarIconName", data["avatarIconName"] as? String)
        }.apply()

        CarSoulWidgetProvider.updateAllWidgets(context)
    }

    /** Только строка ассистента и уровень — без перезаписи пробега/статуса. */
    private fun patchWidgetMessage(context: Context, data: Map<String, Any?>) {
        val prefs: SharedPreferences =
            context.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
        prefs.edit().apply {
            data["lastMessage"]?.let { putString("lastMessage", it as? String) }
            data["lastMessageLevel"]?.let { putString("lastMessageLevel", it as? String) }
            data["lastMessageCritical"]?.let { putString("lastMessageCritical", it as? String) }
            data["criticalBanner"]?.let { putString("criticalBanner", it as? String) }
        }.apply()
        CarSoulWidgetProvider.updateAllWidgets(context)
    }
}

