package com.comsats.signverse

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var cameraView: SignRecognitionPlatformView? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(
            messenger,
            "com.comsats.signverse/hand_landmarks",
        ).setStreamHandler(SignLandmarkStreamHandler())

        MethodChannel(
            messenger,
            "com.comsats.signverse/sign_recognition",
        ).setMethodCallHandler { call, result ->
            val view = cameraView
            when (call.method) {
                "start" -> {
                    if (view == null) {
                        result.error(
                            "CAMERA_VIEW_UNAVAILABLE",
                            "The native camera view has not been created.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    view.start()
                    result.success(null)
                }
                "stop" -> {
                    view?.stop()
                    result.success(null)
                }
                "switchCamera" -> {
                    if (view == null) {
                        result.error(
                            "CAMERA_VIEW_UNAVAILABLE",
                            "The native camera view has not been created.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    view.switchCamera()
                    result.success(null)
                }
                "setRecognitionMode" -> {
                    if (view == null) {
                        result.error(
                            "CAMERA_VIEW_UNAVAILABLE",
                            "The native camera view has not been created.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    val mode = call.argument<String>("mode")
                    if (mode == null) {
                        result.error(
                            "INVALID_RECOGNITION_MODE",
                            "A recognition mode is required.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    try {
                        view.setRecognitionMode(mode)
                        result.success(null)
                    } catch (error: IllegalArgumentException) {
                        result.error("INVALID_RECOGNITION_MODE", error.message, null)
                    }
                }
                "clearRecognition" -> {
                    view?.clearRecognition()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        flutterEngine
            .platformViewsController
            .registry
            .registerViewFactory(
                "signverse/hand_camera",
                SignRecognitionViewFactory(
                    lifecycleOwner = this,
                    onViewCreated = { view -> cameraView = view },
                    onViewDisposed = { view ->
                        if (cameraView === view) cameraView = null
                    },
                ),
            )
    }

    inner class SignLandmarkStreamHandler : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            SignLandmarkEventSink.sink = events
        }

        override fun onCancel(arguments: Any?) {
            SignLandmarkEventSink.sink = null
        }
    }
}
