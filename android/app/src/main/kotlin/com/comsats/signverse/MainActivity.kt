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
                    view.start { error ->
                        if (error == null) result.success(null) else result.error(error.code, error.message, null)
                    }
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
                    view.switchCamera { error ->
                        if (error == null) result.success(null) else result.error(error.code, error.message, null)
                    }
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
                        view.setRecognitionMode(mode, call.argument<Boolean>("sentence") ?: false)
                        result.success(null)
                    } catch (error: IllegalArgumentException) {
                        result.error("INVALID_RECOGNITION_MODE", error.message, null)
                    }
                }
                "clearRecognition" -> {
                    view?.clearRecognition()
                    result.success(null)
                }
                "startRecording" -> {
                    if (view == null) {
                        result.error("CAMERA_VIEW_UNAVAILABLE", "The native camera view has not been created.", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val label = LandmarkRecorder.Label(
                            kind = call.argument<String>("kind") ?: "",
                            classIndex = call.argument<Int>("classIndex") ?: -1,
                            urdu = call.argument<String>("urduLabel") ?: "",
                            english = call.argument<String>("englishLabel") ?: "",
                        )
                        view.startRecording(label)
                        result.success(view.recordingRoot.absolutePath)
                    } catch (error: IllegalArgumentException) {
                        result.error("INVALID_RECORDING_LABEL", error.message, null)
                    } catch (error: IllegalStateException) {
                        result.error("RECORDING_UNAVAILABLE", error.message, null)
                    }
                }
                "stopRecording" -> {
                    if (view == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    view.stopRecording { outcome ->
                        outcome.fold(
                            onSuccess = { saved ->
                                result.success(
                                    saved?.let {
                                        mapOf(
                                            "path" to it.file.absolutePath,
                                            "frames" to it.frames,
                                            "handFrames" to it.handFrames,
                                            "durationMs" to it.durationMs,
                                            "truncated" to it.truncated,
                                        )
                                    },
                                )
                            },
                            onFailure = { error ->
                                result.error("RECORDING_SAVE_ERROR", error.message ?: "Could not save the recording.", null)
                            },
                        )
                    }
                }
                "cancelRecording" -> {
                    view?.cancelRecording()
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
