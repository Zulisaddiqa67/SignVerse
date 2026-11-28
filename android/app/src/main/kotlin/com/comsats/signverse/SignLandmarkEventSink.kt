package com.comsats.signverse

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

object SignLandmarkEventSink {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    var sink: EventChannel.EventSink? = null

    fun emit(frame: Map<String, Any?>) {
        mainHandler.post {
            sink?.success(frame)
        }
    }

    fun error(code: String, message: String) {
        mainHandler.post {
            sink?.error(code, message, null)
        }
    }
}
