package ru.carsoul.app

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Нужен Android MediaSessionManager.getActiveSessions(...).
 * Сами уведомления не читаем — только даём доступ к активным сессиям.
 */
class CarsoulNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification?) {}

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {}
}
