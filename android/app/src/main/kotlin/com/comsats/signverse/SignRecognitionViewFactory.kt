package com.comsats.signverse

import android.content.Context
import androidx.lifecycle.LifecycleOwner
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class SignRecognitionViewFactory(
    private val lifecycleOwner: LifecycleOwner,
    private val onViewCreated: (SignRecognitionPlatformView) -> Unit,
    private val onViewDisposed: (SignRecognitionPlatformView) -> Unit,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view = SignRecognitionPlatformView(
            context = context,
            lifecycleOwner = lifecycleOwner,
            onDisposed = onViewDisposed,
        )
        onViewCreated(view)
        return view
    }
}
