package com.muhammedapps.mamiasistan

import android.service.notification.NotificationListenerService

/**
 * "Bildirimlerimi oku" için. Yalnızca istendiğinde o anki bildirimler okunur;
 * hiçbiri kaydedilmez. Kullanıcı sistem ayarlarından açmadan çalışmaz.
 */
class NotificationReader : NotificationListenerService() {
    companion object {
        var instance: NotificationReader? = null
    }

    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        instance = null
    }
}
