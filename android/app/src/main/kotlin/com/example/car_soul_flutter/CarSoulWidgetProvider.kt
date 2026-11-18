package com.example.car_soul_flutter

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.content.SharedPreferences
import android.app.PendingIntent
import android.view.View
import android.graphics.BitmapFactory
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.BitmapShader
import android.util.Log
import java.io.File

class CarSoulWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    private fun updateAppWidget(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int) {
        try {
            val prefs: SharedPreferences =
                context.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
            val views = buildRemoteViews(context, prefs)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        } catch (e: Exception) {
            Log.e(TAG, "Widget update failed for id=$appWidgetId", e)
        }
    }

    companion object {
        private const val TAG = "CarSoulWidget"

        private const val COLOR_CRITICAL = 0xFFB71C1C.toInt()
        private const val COLOR_WARNING = 0xFFE65100.toInt()
        private const val COLOR_MUTED = 0xFF757575.toInt()

        private fun toCircleBitmap(src: Bitmap): Bitmap {
            val size = minOf(src.width, src.height)
            val x = (src.width - size) / 2
            val y = (src.height - size) / 2
            val squared = Bitmap.createBitmap(src, x, y, size, size)
            val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            paint.shader = BitmapShader(squared, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            val r = size / 2f
            canvas.drawCircle(r, r, r, paint)
            return out
        }

        // setTextColor/setTextStyle на RemoteViews — только с API 31; minSdk 26 → setInt.
        private fun RemoteViews.setTextViewColorCompat(viewId: Int, color: Int) {
            setInt(viewId, "setTextColor", color)
        }

        private fun RemoteViews.bindLastMessage(
            lastMessage: String,
            level: String,
            criticalFlag: String,
            criticalBanner: String,
        ) {
            setTextViewText(R.id.widget_last_message, lastMessage)
            val isCritical = criticalFlag == "true" || level == "critical"
            val isWarning = level == "warning"
            val textColor = when {
                isCritical -> COLOR_CRITICAL
                isWarning -> COLOR_WARNING
                else -> COLOR_MUTED
            }
            setTextViewColorCompat(R.id.widget_last_message, textColor)

            val banner = criticalBanner.trim()
            if (banner.isNotEmpty()) {
                setViewVisibility(R.id.widget_critical_banner, View.VISIBLE)
                setTextViewText(R.id.widget_critical_banner, banner)
            } else {
                setViewVisibility(R.id.widget_critical_banner, View.GONE)
            }
        }

        private fun buildRemoteViews(context: Context, prefs: SharedPreferences): RemoteViews {
            val carName = prefs.getString("carName", "Car Soul") ?: "Car Soul"
            val mileage = prefs.getString("mileage", "Пробег: — км") ?: "Пробег: — км"
            val status = prefs.getString("status", "Статус: —") ?: "Статус: —"
            val recs = prefs.getString("recs", "Рекомендации: —") ?: "Рекомендации: —"
            val lastMessage = prefs.getString("lastMessage", "Сообщение: —") ?: "Сообщение: —"
            val lastMessageLevel = prefs.getString("lastMessageLevel", "normal") ?: "normal"
            val lastMessageCritical = prefs.getString("lastMessageCritical", "false") ?: "false"
            val criticalBanner = prefs.getString("criticalBanner", "") ?: ""
            val oilStatus = prefs.getString("oilStatus", "") ?: ""
            val voltage = prefs.getString("voltage", "") ?: ""
            val address = prefs.getString("address", "") ?: ""
            val avatarPath = prefs.getString("avatarPath", null)

            return RemoteViews(context.packageName, R.layout.widget_carsoul).apply {
                setTextViewText(R.id.widget_car_name, carName)
                setTextViewText(R.id.widget_mileage, mileage)
                setTextViewText(R.id.widget_status, status)
                setTextViewText(R.id.widget_recs, recs)
                bindLastMessage(
                    lastMessage,
                    lastMessageLevel,
                    lastMessageCritical,
                    criticalBanner,
                )
                setTextViewText(
                    R.id.widget_oil_status,
                    if (oilStatus.isNotBlank()) oilStatus else "Масло: —"
                )
                setTextViewText(
                    R.id.widget_voltage,
                    if (voltage.isNotBlank()) "Напряжение: $voltage" else "Напряжение: —"
                )
                setTextViewText(
                    R.id.widget_address,
                    if (address.isNotBlank()) "Адрес: $address" else "Адрес: —"
                )

                var avatarSet = false
                if (!avatarPath.isNullOrBlank()) {
                    try {
                        val f = File(avatarPath)
                        if (f.exists()) {
                            val bmp = BitmapFactory.decodeFile(f.absolutePath)
                            if (bmp != null) {
                                setImageViewBitmap(R.id.widget_avatar, toCircleBitmap(bmp))
                                avatarSet = true
                            }
                        }
                    } catch (_: Exception) {
                    }
                }
                if (!avatarSet) {
                    setImageViewResource(R.id.widget_avatar, R.mipmap.ic_launcher)
                }

                val openChatIntent = Intent(context, MainActivity::class.java).apply {
                    putExtra("open_tab", "chat")
                }
                val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                setOnClickPendingIntent(
                    R.id.widget_avatar,
                    PendingIntent.getActivity(context, 1001, openChatIntent, piFlags)
                )
                fun tripIntent(action: String, code: Int): PendingIntent {
                    val intent = Intent(context, MainActivity::class.java).apply {
                        putExtra("widget_action", action)
                    }
                    return PendingIntent.getActivity(context, code, intent, piFlags)
                }
                setOnClickPendingIntent(R.id.widget_go, tripIntent("go", 1101))
                setOnClickPendingIntent(R.id.widget_stop, tripIntent("stop", 1102))
                setOnClickPendingIntent(R.id.widget_sos, tripIntent("sos", 1103))
            }
        }

        fun updateAllWidgets(context: Context) {
            try {
                val appWidgetManager = AppWidgetManager.getInstance(context)
                val thisWidget = ComponentName(context, CarSoulWidgetProvider::class.java)
                val appWidgetIds = appWidgetManager.getAppWidgetIds(thisWidget)
                if (appWidgetIds.isEmpty()) return
                val prefs = context.getSharedPreferences("car_soul_widget", Context.MODE_PRIVATE)
                val views = buildRemoteViews(context, prefs)
                for (id in appWidgetIds) {
                    appWidgetManager.updateAppWidget(id, views)
                }
            } catch (e: Exception) {
                Log.e(TAG, "updateAllWidgets failed", e)
            }
        }
    }
}
