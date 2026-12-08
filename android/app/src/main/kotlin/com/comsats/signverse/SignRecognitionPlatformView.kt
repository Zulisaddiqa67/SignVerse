package com.comsats.signverse

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.hardware.display.DisplayManager
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Build
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.util.Size
import android.view.Surface
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.MPImage
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarkerResult
import io.flutter.plugin.platform.PlatformView
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class SignRecognitionPlatformView(
    context: Context,
    private val lifecycleOwner: LifecycleOwner,
    private val onDisposed: (SignRecognitionPlatformView) -> Unit,
) : FrameLayout(context), PlatformView {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val previewView = PreviewView(context).apply {
        layoutParams = LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT,
        )
        scaleType = PreviewView.ScaleType.FILL_CENTER
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
    }
    private val overlayView = HandOverlayView(context)
    private val inferenceInFlight = AtomicBoolean(false)
    private val frameLock = Any()
    private val cameraExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    @Volatile
    private var handLandmarker: HandLandmarker? = null
    @Volatile
    private var classifier: PslLandmarkClassifier? = null
    @Volatile
    private var recognitionMode = "alphabet"
    @Volatile
    private var sentenceMode = false
    private val recorder = LandmarkRecorder()
    @Volatile
    private var modelInitError: String? = null
    @Volatile
    private var lastRecognitionTimestampMs = -1L
    @Volatile
    private var lastEmittedStatusKey: String? = null

    private var activeBitmap: Bitmap? = null

    @Volatile
    private var cameraProvider: ProcessCameraProvider? = null
    private var imageAnalysis: ImageAnalysis? = null
    private var preview: Preview? = null

    /**
     * The activity handles rotation itself (configChanges), so CameraX is not
     * rebuilt on rotation. Without updating targetRotation, frames would reach
     * MediaPipe sideways after the phone is turned, breaking recognition.
     */
    private val displayManager = context.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
    private val displayListener = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId: Int) = Unit
        override fun onDisplayRemoved(displayId: Int) = Unit
        override fun onDisplayChanged(displayId: Int) {
            if (displayId == display?.displayId) updateTargetRotation()
        }
    }
    private var displayListenerRegistered = false
    @Volatile
    private var lensFacing = CameraSelector.LENS_FACING_FRONT

    @Volatile
    private var running = false
    @Volatile
    private var cameraSwitchInProgress = false

    /** Mirroring of the frame currently inside MediaPipe (only one is in flight). */
    @Volatile
    private var inFlightMirrored = true

    /** Replies to pending Flutter start() calls once the camera is bound or fails. */
    private val startCallbacks = ArrayList<(CameraError?) -> Unit>()

    @Volatile
    private var disposed = false
    private var bindingGeneration = 0
    private var lastTimestampMs = -1L

    init {
        addView(previewView)
        addView(overlayView)
    }

    override fun getView(): View = this

    private fun currentRotation(): Int = display?.rotation ?: Surface.ROTATION_0

    private fun updateTargetRotation() {
        val rotation = currentRotation()
        imageAnalysis?.targetRotation = rotation
        preview?.targetRotation = rotation
    }

    private fun setDisplayListener(enabled: Boolean) {
        if (enabled == displayListenerRegistered) return
        if (enabled) displayManager.registerDisplayListener(displayListener, mainHandler)
        else displayManager.unregisterDisplayListener(displayListener)
        displayListenerRegistered = enabled
    }

    override fun dispose() {
        if (disposed) return
        if (running) {
            // Flutter still thinks the camera runs; tell it the view is gone.
            Log.w("SignRecognition", "Camera view disposed while running.")
            SignLandmarkEventSink.error("CAMERA_VIEW_DISPOSED", "The camera view was closed.")
        }
        disposed = true
        running = false
        bindingGeneration++
        cameraProvider?.unbindAll()
        imageAnalysis?.clearAnalyzer()
        imageAnalysis = null
        preview = null
        setDisplayListener(false)
        cameraSwitchInProgress = false
        completeStart(CameraError("CAMERA_VIEW_DISPOSED", "The camera view was closed."))
        onDisposed(this)
        cameraExecutor.execute {
            handLandmarker?.close()
            handLandmarker = null
            classifier?.close()
            classifier = null
            clearActiveFrame()
            cameraExecutor.shutdown()
        }
    }

    /**
     * Starts the camera. [onDone] runs on the main thread once the camera is
     * bound (null) or has failed, so Flutter's Start button reflects reality.
     */
    fun start(onDone: (CameraError?) -> Unit = {}) {
        if (disposed) {
            onDone(CameraError("CAMERA_VIEW_DISPOSED", "The camera view was closed."))
            return
        }
        val alreadyStarting = startCallbacks.isNotEmpty()
        if (running && imageAnalysis != null && !alreadyStarting) {
            onDone(null) // already running
            return
        }
        startCallbacks.add(onDone)
        if (alreadyStarting) return // replied together with the start in progress
        running = true
        val generation = ++bindingGeneration
        cameraExecutor.execute {
            try {
                if (handLandmarker == null) {
                    handLandmarker = createHandLandmarker()
                }
                if (classifier == null && modelInitError == null) {
                    try {
                        classifier = PslLandmarkClassifier(context).also {
                            it.setMode(recognitionMode, sentenceMode)
                        }
                    } catch (error: Exception) {
                        // The camera still starts; recognition reports model_error.
                        modelInitError = error.message ?: "Could not load PSL models."
                        reportError("MODEL_INIT_ERROR", modelInitError!!)
                    }
                }
                mainHandler.post {
                    if (running && !disposed && generation == bindingGeneration) {
                        bindCamera(generation, lensFacing) { error ->
                            if (error != null && generation == bindingGeneration) {
                                running = false
                            }
                            completeStart(error)
                        }
                    }
                }
            } catch (error: Exception) {
                mainHandler.post {
                    if (generation == bindingGeneration) running = false
                    completeStart(
                        CameraError(
                            "MEDIAPIPE_INIT_ERROR",
                            error.message ?: "Could not initialize Hand Landmarker",
                        ),
                    )
                }
            }
        }
    }

    private fun completeStart(error: CameraError?) {
        if (startCallbacks.isEmpty()) return
        val callbacks = startCallbacks.toList()
        startCallbacks.clear()
        callbacks.forEach { it(error) }
    }

    fun stop() {
        // A start that has not finished binding is cancelled.
        completeStart(CameraError("CAMERA_START_CANCELLED", "Camera start was cancelled."))
        if (disposed || (!running && imageAnalysis == null)) return
        running = false
        cameraSwitchInProgress = false
        bindingGeneration++
        imageAnalysis?.clearAnalyzer()
        imageAnalysis = null
        preview = null
        cameraProvider?.unbindAll()
        setDisplayListener(false)
        classifier?.clear()
        recorder.cancel()
        lastRecognitionTimestampMs = -1L
        lastEmittedStatusKey = null
        overlayView.setHands(emptyList(), 0, 0)
    }

    /** [sentence] = true selects the sentence-builder timing (see PslLandmarkClassifier.setMode). */
    fun setRecognitionMode(mode: String, sentence: Boolean = false) {
        require(mode == "alphabet" || mode == "word") {
            "Recognition mode must be 'alphabet' or 'word'."
        }
        recognitionMode = mode
        sentenceMode = sentence
        lastRecognitionTimestampMs = -1L
        lastEmittedStatusKey = null
        classifier?.setMode(mode, sentence)
    }

    /** Folder for data-collection takes: app-specific storage, no permission needed. */
    val recordingRoot: File
        get() = File(context.getExternalFilesDir(null) ?: context.filesDir, "psl_recordings")

    internal fun startRecording(label: LandmarkRecorder.Label) {
        check(running && !disposed) { "Start the camera before recording." }
        recorder.start(recordingRoot, label, device = "${Build.MANUFACTURER} ${Build.MODEL}")
    }

    /** Writes the take on the camera thread and reports back on the main thread. */
    internal fun stopRecording(onDone: (Result<LandmarkRecorder.Saved?>) -> Unit) {
        val work = Runnable {
            val outcome = runCatching { recorder.stop() }
            mainHandler.post { onDone(outcome) }
        }
        if (cameraExecutor.isShutdown) work.run() else cameraExecutor.execute(work)
    }

    fun cancelRecording() {
        recorder.cancel()
    }

    fun clearRecognition() {
        classifier?.clear()
    }

    /**
     * Switches between the front and back camera. If the other camera cannot
     * be opened, the previous camera is bound again so the preview never stays
     * black. [onDone] runs on the main thread when the switch has finished.
     */
    fun switchCamera(onDone: (CameraError?) -> Unit = {}) {
        if (!running || disposed || imageAnalysis == null) {
            onDone(CameraError("CAMERA_NOT_RUNNING", "Start the camera before switching."))
            return
        }
        if (cameraSwitchInProgress) {
            onDone(CameraError("CAMERA_SWITCH_BUSY", "The previous camera switch is still completing."))
            return
        }
        val previous = lensFacing
        val candidate = if (previous == CameraSelector.LENS_FACING_FRONT) {
            CameraSelector.LENS_FACING_BACK
        } else {
            CameraSelector.LENS_FACING_FRONT
        }
        cameraSwitchInProgress = true
        classifier?.clear()
        lastRecognitionTimestampMs = -1L
        lastEmittedStatusKey = null
        overlayView.setHands(emptyList(), 0, 0)
        val generation = ++bindingGeneration
        Log.i("SignRecognition", "Switching camera to ${if (candidate == CameraSelector.LENS_FACING_BACK) "back" else "front"}.")
        bindCamera(generation, candidate) { error ->
            if (error == null || !running || disposed || generation != bindingGeneration) {
                cameraSwitchInProgress = false
                onDone(error)
                return@bindCamera
            }
            // Fall back to the camera that was working.
            val fallbackGeneration = ++bindingGeneration
            bindCamera(fallbackGeneration, previous) { fallbackError ->
                cameraSwitchInProgress = false
                if (fallbackError != null && fallbackGeneration == bindingGeneration) running = false
                onDone(
                    CameraError(
                        error.code,
                        "${error.message} " + if (fallbackError == null) {
                            "The previous camera is still in use."
                        } else {
                            "The previous camera could not be reopened either."
                        },
                    ),
                )
            }
        }
    }

    private fun createHandLandmarker(): HandLandmarker {
        val baseOptions = BaseOptions.builder()
            .setModelAssetPath("hand_landmarker.task")
            .setDelegate(Delegate.CPU)
            .build()
        val options = HandLandmarker.HandLandmarkerOptions.builder()
            .setBaseOptions(baseOptions)
            .setRunningMode(RunningMode.LIVE_STREAM)
            .setNumHands(2)
            .setMinHandDetectionConfidence(0.5f)
            .setMinHandPresenceConfidence(0.5f)
            .setMinTrackingConfidence(0.5f)
            .setResultListener(::onLandmarkResult)
            .setErrorListener { error ->
                clearActiveFrame()
                reportError(
                    "MEDIAPIPE_ERROR",
                    error.message ?: "Hand Landmarker failed",
                )
            }
            .build()
        return HandLandmarker.createFromOptions(context, options)
    }

    /**
     * Binds preview + analysis for [requestedLensFacing]. [onBound] is called
     * exactly once on the main thread: null on success, or the error.
     */
    private fun bindCamera(
        generation: Int,
        requestedLensFacing: Int,
        onBound: (CameraError?) -> Unit,
    ) {
        if (!running || disposed || generation != bindingGeneration) {
            onBound(CameraError("CAMERA_START_CANCELLED", "Camera start was cancelled."))
            return
        }
        if (ContextCompat.checkSelfPermission(
                context,
                android.Manifest.permission.CAMERA,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            onBound(CameraError("CAMERA_PERMISSION_DENIED", "Camera permission is not granted."))
            return
        }
        val selector = CameraSelector.Builder()
            .requireLensFacing(requestedLensFacing)
            .build()
        val providerFuture = ProcessCameraProvider.getInstance(context)
        providerFuture.addListener({
            if (!running || disposed || generation != bindingGeneration) {
                onBound(CameraError("CAMERA_START_CANCELLED", "Camera start was cancelled."))
                return@addListener
            }
            try {
                val provider = providerFuture.get()
                cameraProvider = provider
                if (!provider.hasCamera(selector)) {
                    onBound(
                        CameraError(
                            if (requestedLensFacing == lensFacing) "CAMERA_UNAVAILABLE" else "CAMERA_SWITCH_UNAVAILABLE",
                            if (requestedLensFacing == CameraSelector.LENS_FACING_FRONT) {
                                "This device does not report an available front camera."
                            } else {
                                "This device does not report an available back camera."
                            },
                        ),
                    )
                    return@addListener
                }

                // Preview and analysis share a 4:3 aspect ratio so the landmark
                // overlay lines up with the preview.
                val aspect = AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY
                val rotation = currentRotation()
                val newPreview = Preview.Builder()
                    .setResolutionSelector(ResolutionSelector.Builder().setAspectRatioStrategy(aspect).build())
                    .setTargetRotation(rotation)
                    .build()
                    .also { it.setSurfaceProvider(previewView.surfaceProvider) }
                val resolutionSelector = ResolutionSelector.Builder()
                    .setAspectRatioStrategy(aspect)
                    .setResolutionStrategy(
                        ResolutionStrategy(
                            Size(640, 480),
                            ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER,
                        ),
                    )
                    .build()
                val analysis = ImageAnalysis.Builder()
                    .setResolutionSelector(resolutionSelector)
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
                    .setTargetRotation(rotation)
                    .build()
                // Each frame carries the lens it came from, so frames that are
                // still queued during a switch are not mirrored wrongly.
                val mirrored = requestedLensFacing == CameraSelector.LENS_FACING_FRONT
                analysis.setAnalyzer(cameraExecutor) { proxy -> processImage(proxy, mirrored) }

                imageAnalysis?.clearAnalyzer()
                provider.unbindAll()
                provider.bindToLifecycle(
                    lifecycleOwner,
                    selector,
                    newPreview,
                    analysis,
                )
                imageAnalysis = analysis
                preview = newPreview
                lensFacing = requestedLensFacing
                setDisplayListener(true)
                Log.i("SignRecognition", "Camera bound: ${if (mirrored) "front" else "back"}.")
                onBound(null)
            } catch (error: Exception) {
                Log.e("SignRecognition", "Camera bind failed", error)
                imageAnalysis = null
                onBound(
                    CameraError(
                        "CAMERA_BIND_ERROR",
                        error.message ?: "Could not start the selected camera.",
                    ),
                )
            }
        }, ContextCompat.getMainExecutor(context))
    }

    private fun processImage(imageProxy: androidx.camera.core.ImageProxy, mirrored: Boolean) {
        if (!running || disposed || handLandmarker == null ||
            !inferenceInFlight.compareAndSet(false, true)
        ) {
            imageProxy.close()
            return
        }

        var bitmap: Bitmap? = null
        try {
            // CameraX converts the RGBA_8888 frame (handling row stride) in native code,
            // replacing the former per-pixel Kotlin loop.
            bitmap = imageProxy.toBitmap()
            val timestamp = maxOf(SystemClock.uptimeMillis(), lastTimestampMs + 1)
            lastTimestampMs = timestamp
            val matrix = Matrix().apply {
                postRotate(imageProxy.imageInfo.rotationDegrees.toFloat())
                if (mirrored) postScale(-1f, 1f)
            }
            val uprightBitmap = Bitmap.createBitmap(
                bitmap,
                0,
                0,
                bitmap.width,
                bitmap.height,
                matrix,
                true,
            )
            if (uprightBitmap !== bitmap) {
                bitmap.recycle()
                bitmap = uprightBitmap
            }

            synchronized(frameLock) {
                activeBitmap = bitmap
            }
            val image: MPImage = BitmapImageBuilder(bitmap).build()
            inFlightMirrored = mirrored
            handLandmarker?.detectAsync(image, timestamp)
        } catch (error: Exception) {
            clearActiveFrame()
            reportError(
                "FRAME_PROCESSING_ERROR",
                error.message ?: "Could not process camera frame.",
            )
        } finally {
            imageProxy.close()
        }
    }

    private fun onLandmarkResult(result: HandLandmarkerResult, input: MPImage) {
        clearActiveFrame()
        if (!running || disposed) return

        val now = result.timestampMs()
        val mirrored = inFlightMirrored
        // The classifier runs on every result (word mode needs every frame);
        // it throttles alphabet inference to inference_interval_ms itself.
        val recognition = modelInitError?.let {
            mapOf("mode" to recognitionMode, "status" to "model_error", "message" to it)
        } ?: classifier?.recognize(result, mirrored, input.width, input.height, now)

        if (recorder.isRecording) {
            val recordedHands = result.landmarks().mapIndexed { i, landmarks ->
                val category = result.handedness().getOrNull(i)?.firstOrNull()
                val values = FloatArray(LandmarkRecorder.LANDMARK_VALUES)
                landmarks.take(LandmarkRecorder.LANDMARK_COUNT).forEachIndexed { p, point ->
                    values[p * 3] = point.x()
                    values[p * 3 + 1] = point.y()
                    values[p * 3 + 2] = point.z()
                }
                LandmarkRecorder.RecordedHand(
                    category?.categoryName() ?: "",
                    category?.score()?.toDouble() ?: 0.0,
                    values,
                )
            }.filter { it.handedness.isNotBlank() }
            recorder.addFrame(now, input.width, input.height, mirrored, recordedHands)
        }

        val overlayPoints = result.landmarks().map { landmarks ->
            landmarks.map { it.x() to it.y() }
        }
        mainHandler.post {
            if (running && !disposed) overlayView.setHands(overlayPoints, input.width, input.height)
        }

        // Flutter only needs status updates: send one when something visible changes,
        // otherwise at most once per inference interval.
        val handCount = overlayPoints.size
        val statusKey = "${recognition?.get("status")}|${recognition?.get("classIndex")}|$handCount"
        val interval = classifier?.inferenceIntervalMs ?: 150L
        val changed = statusKey != lastEmittedStatusKey || recognition?.get("isNew") == true
        if (!changed && now - lastRecognitionTimestampMs < interval) return
        lastRecognitionTimestampMs = now
        lastEmittedStatusKey = statusKey

        val hands = result.handedness().take(handCount).map { categories ->
            val category = categories.firstOrNull()
            mapOf(
                "handedness" to (category?.categoryName()?.takeIf(String::isNotBlank) ?: "Hand"),
                "handednessScore" to (category?.score()?.toDouble() ?: 0.0),
            )
        }
        val payload = mapOf(
            "timestampMs" to now,
            "inferenceTimeMs" to (SystemClock.uptimeMillis() - now).coerceAtLeast(0),
            "imageWidth" to input.width,
            "imageHeight" to input.height,
            "mirrored" to mirrored,
            "handednessConvention" to "MediaPipe categoryName",
            "hands" to hands,
            "recordingFrames" to (if (recorder.isRecording) recorder.frameCount else null),
        ) + (recognition?.let { mapOf("recognition" to it) } ?: emptyMap())

        mainHandler.post {
            if (running && !disposed) SignLandmarkEventSink.emit(payload)
        }
    }

    private fun reportError(code: String, message: String) {
        Log.e("SignRecognition", "$code: $message")
        mainHandler.post {
            if (!disposed) SignLandmarkEventSink.error(code, message)
        }
    }

    private fun clearActiveFrame() {
        synchronized(frameLock) {
            activeBitmap?.let { bitmap ->
                if (!bitmap.isRecycled) bitmap.recycle()
            }
            activeBitmap = null
            inferenceInFlight.set(false)
        }
    }
}

private class HandOverlayView(context: Context) : View(context) {
    private var hands: List<List<Pair<Float, Float>>> = emptyList()
    private var sourceWidth = 0
    private var sourceHeight = 0
    private val pointPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(167, 139, 250)
        style = Paint.Style.FILL
    }
    private val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(109, 91, 208)
        style = Paint.Style.STROKE
        strokeWidth = 5f
    }

    fun setHands(
        hands: List<List<Pair<Float, Float>>>,
        sourceWidth: Int,
        sourceHeight: Int,
    ) {
        this.hands = hands
        this.sourceWidth = sourceWidth
        this.sourceHeight = sourceHeight
        postInvalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        if (sourceWidth <= 0 || sourceHeight <= 0) return
        val scale = maxOf(
            width.toFloat() / sourceWidth,
            height.toFloat() / sourceHeight,
        )
        val offsetX = (width - sourceWidth * scale) / 2f
        val offsetY = (height - sourceHeight * scale) / 2f
        fun screenPoint(point: Pair<Float, Float>) =
            (point.first * sourceWidth * scale + offsetX) to
                (point.second * sourceHeight * scale + offsetY)

        hands.forEach { points ->
            if (points.size < 21) return@forEach
            val connections = listOf(
                0 to 1, 1 to 2, 2 to 3, 3 to 4,
                0 to 5, 5 to 6, 6 to 7, 7 to 8,
                5 to 9, 9 to 10, 10 to 11, 11 to 12,
                9 to 13, 13 to 14, 14 to 15, 15 to 16,
                13 to 17, 17 to 18, 18 to 19, 19 to 20,
                0 to 17,
            )
            connections.forEach { (start, end) ->
                val first = screenPoint(points[start])
                val second = screenPoint(points[end])
                canvas.drawLine(first.first, first.second, second.first, second.second, linePaint)
            }
            points.forEach { point ->
                val screen = screenPoint(point)
                canvas.drawCircle(screen.first, screen.second, 8f, pointPaint)
            }
        }
    }
}

/** A camera failure reported back to Flutter through the method channel. */
class CameraError(val code: String, override val message: String) : Exception(message)
