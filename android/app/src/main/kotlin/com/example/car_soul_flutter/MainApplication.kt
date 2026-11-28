package com.example.car_soul_flutter

import android.app.Application
import com.yandex.mapkit.MapKitFactory

/**
 * Инициализация Yandex MapKit до запуска Activity.
 * Без вызова MapKitFactory.setApiKey() карта может не отображаться (пустой экран).
 */
class MainApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        MapKitFactory.setApiKey("a44be82f-4686-44bf-902b-fc91554eafa0")
        MapKitFactory.setLocale("ru_RU")
    }
}
