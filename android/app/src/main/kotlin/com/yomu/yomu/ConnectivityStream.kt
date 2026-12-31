package com.yomu.yomu

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/** Informa a Flutter si hay una red disponible, y cada vez que cambia. */
class ConnectivityStream(context: Context) : EventChannel.StreamHandler {

    private val manager =
        context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private var callback: ConnectivityManager.NetworkCallback? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        events.success(manager.activeNetwork != null)
        val created = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = send(true)

            override fun onLost(network: Network) = send(false)

            // Los avisos llegan en otro hilo y Flutter exige el principal.
            private fun send(available: Boolean) {
                mainHandler.post { if (callback === this) events.success(available) }
            }
        }
        callback = created
        manager.registerDefaultNetworkCallback(created)
    }

    override fun onCancel(arguments: Any?) {
        callback?.let(manager::unregisterNetworkCallback)
        callback = null
    }
}
