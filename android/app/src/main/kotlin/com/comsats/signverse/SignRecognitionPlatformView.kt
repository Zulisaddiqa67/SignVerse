package com.comsats.signverse

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.util.Size
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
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
import java.nio.ByteBuffer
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
    private var modelInitError: String? = null
    @Volatile
    private var lastRecognitionTimestampMs = -1L

    private var activeBitmap: Bitmap? = null

    @Volatile
    private var cameraProvider: ProcessCameraProvider? = null
    private var imageAnalysis: ImageAnalysis? = null
    @Volatile
    private var lensFacing = CameraSelector.LENS_FACING_FRONT

    @Volatile
    private var running = false

    @Volatile
    private var disposed = false
    private var bindingGeneration = 0
    private var lastTimestampMs = -1L

    init {
        addView(previewView)
        addView(overlayView)
    }

    override fun getView(): View = this

    override fun dispose() {
        if (disposed) return
        disposed = true
        running = false
        bindingGeneration++
        cameraProvider?.unbindAll()
        imageAnalysis?.clearAnalyzer()
        imageAnalysis = null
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

    fun start() {
        if (disposed || running) return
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
                            it.setMode(recognitionMode)
                        }
                    } catch (error: Exception) {
                        modelInitError = error.message ?: "Could not load PSL models."
                        reportError("MODEL_INIT_ERROR", modelInitError!!)
                    }
                }
                mainHandler.post {
                    if (running && !disposed && generation == bindingGeneration) {
                        bindCamera(generation)
                    }
                }
            } catch (error: Exception) {
                running = false
                reportError(
                    "MEDIAPIPE_INIT_ERROR",
                    error.message ?: "Could not initialize Hand Landmarker",
                )
            }
        }
    }

    fun stop() {
        if (disposed || (!running && imageAnalysis == null)) return
        running = false
        bindingGeneration++
        cameraProvider?.unbindAll()
        imageAnalysis?.clearAnalyzer()
        imageAnalysis = null
        classifier?.clear()
        lastRecognitionTimestampMs = -1L
        overlayView.setHands(emptyList(), 0, 0)
    }

    fun setRecognitionMode(mode: String) {
        require(mode == "alphabet" || mode == "word") {
            "Recognition mode must be 'alphabet' or 'word'."
        }
        recognitionMode = mode
        lastRecognitionTimestampMs = -1L
        classifier?.setMode(mode)
    }

    fun clearRecognition() {
        classifier?.clear()
    }

    fun switchCamera() {
        if (!running || disposed) {
            reportError("CAMERA_NOT_RUNNING", "Start the camera before switching.")
            return
        }
        val candidate = if (lensFacing == CameraSelector.LENS_FACING_FRONT) {
            CameraSelector.LENS_FACING_BACK
        } else {
            CameraSelector.LENS_FACING_FRONT
        }
        classifier?.clear()
        lastRecognitionTimestampMs = -1L
        val provider = cameraProvider
        if (provider != null) {
            bindCamera(++bindingGeneration, candidate)
        } else {
            reportError("CAMERA_NOT_READY", "Camera is still initializing.")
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

    private fun bindCamera(generation: Int, requestedLensFacing: Int = lensFacing) {
        if (!running || disposed) return
        if (ContextCompat.checkSelfPermission(
                context,
                android.Manifest.permission.CAMERA,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            reportError("CAMERA_PERMISSION_DENIED", "Camera permission is not granted.")
            return
        }
        val selector = CameraSelector.Builder()
            .requireLensFacing(requestedLensFacing)
            .build()
        val providerFuture = ProcessCameraProvider.getInstance(context)
        providerFuture.addListener({
            if (!running || disposed || generation != bindingGeneration) return@addListener
            try {
                val provider = providerFuture.get()
                if (!provider.hasCamera(selector)) {
                    reportError(
                        if (requestedLensFacing == lensFacing) {
                            "CAMERA_UNAVAILABLE"
                        } else {
                            "CAMERA_SWITCH_UNAVAILABLE"
                        },
                        if (requestedLensFacing == CameraSelector.LENS_FACING_FRONT) {
                            "This device does not report an available front camera."
                        } else {
                            "This device does not report an available back camera."
                        },
                    )
                    return@addListener
                }

                val preview = Preview.Builder().build().also {
                    it.setSurfaceProvider(previewView.surfaceProvider)
                }
                val resolutionSelector = ResolutionSelector.Builder()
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
                    .build()
                analysis.setAnalyzer(cameraExecutor, ::processImage)

                imageAnalysis?.clearAnalyzer()
                provider.unbindAll()
                provider.bindToLifecycle(
                    lifecycleOwner,
                    selector,
                    preview,
                    analysis,
                )
                cameraProvider = provider
                imageAnalysis = analysis
                lensFacing = requestedLensFacing
            } catch (error: Exception) {
                reportError(
                    "CAMERA_BIND_ERROR",
                    error.message ?: "Could not start the selected camera.",
                )
            }
        }, ContextCompat.getMainExecutor(context))
    }

    private fun processImage(imageProxy: androidx.camera.core.ImageProxy) {
        if (!running || disposed || handLandmarker == null ||
            !inferenceInFlight.compareAndSet(false, true)
        ) {
            imageProxy.close()
            return
        }

        var bitmap: Bitmap? = null
        try {
            val plane = imageProxy.planes.firstOrNull()
                ?: throw IllegalStateException("Camera frame has no image plane.")
            bitmap = rgbaToBitmap(
                plane.buffer,
                imageProxy.width,
                imageProxy.height,
                plane.rowStride,
                plane.pixelStride,
            )
            val timestamp = maxOf(SystemClock.uptimeMillis(), lastTimestampMs + 1)
            lastTimestampMs = timestamp
            val matrix = Matrix().apply {
                postRotate(imageProxy.imageInfo.rotationDegrees.toFloat())
                if (lensFacing == CameraSelector.LENS_FACING_FRONT) {
                    postScale(-1f, 1f)
                }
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

    private fun rgbaToBitmap(
        buffer: ByteBuffer,
        width: Int,
        height: Int,
        rowStride: Int,
        pixelStride: Int,
    ): Bitmap {
        require(pixelStride >= 4) {
            "Unsupported RGBA pixel stride: $pixelStride"
        }
        val pixels = IntArray(width * height)
        val source = buffer.duplicate()
        val basePosition = source.position()

        for (y in 0 until height) {
            val rowStart = basePosition + y * rowStride
            for (x in 0 until width) {
                val offset = rowStart + x * pixelStride
                if (offset + 3 >= source.limit()) {
                    throw IllegalStateException(
                        "RGBA camera plane ended before the frame was complete.",
                    )
                }
                val red = source.get(offset).toInt() and 0xFF
                val green = source.get(offset + 1).toInt() and 0xFF
                val blue = source.get(offset + 2).toInt() and 0xFF
                val alpha = source.get(offset + 3).toInt() and 0xFF
                pixels[y * width + x] = Color.argb(alpha, red, green, blue)
            }
        }

        return Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).apply {
            setPixels(pixels, 0, width, 0, 0, width, height)
        }
    }

    private fun onLandmarkResult(result: HandLandmarkerResult, input: MPImage) {
        clearActiveFrame()
        if (!running || disposed) return

        val hands = result.landmarks().mapIndexed { handIndex, landmarks ->
            val category = result.handedness().getOrNull(handIndex)?.firstOrNull()
            mapOf(
                "handedness" to (category?.categoryName()?.takeIf(String::isNotBlank) ?: "Hand"),
                "handednessScore" to (category?.score()?.toDouble() ?: 0.0),
                "landmarks" to landmarks.map { landmark ->
                    mapOf(
                        "x" to landmark.x().toDouble(),
                        "y" to landmark.y().toDouble(),
                        "z" to landmark.z().toDouble(),
                    )
                },
            )
        }
        val mirrored = lensFacing == CameraSelector.LENS_FACING_FRONT
        val now = result.timestampMs()
        val inferenceInterval = classifier?.inferenceIntervalMs ?: 200
        val inferenceDue = now - lastRecognitionTimestampMs >= inferenceInterval
        val recognition = if (inferenceDue) {
            lastRecognitionTimestampMs = now
            modelInitError?.let {
                mapOf("mode" to recognitionMode, "status" to "model_error", "message" to it)
            } ?: classifier?.recognize(result, mirrored)
        } else {
            null
        }
        val payload = mapOf(
            "timestampMs" to result.timestampMs(),
            "inferenceTimeMs" to
                (SystemClock.uptimeMillis() - result.timestampMs()).coerceAtLeast(0),
            "imageWidth" to input.width,
            "imageHeight" to input.height,
            "mirrored" to mirrored,
            "coordinateConvention" to "normalized-upright; front input mirrored",
            "handednessConvention" to "MediaPipe categoryName",
            "pointOrder" to "MediaPipe 21-point order; x-y-z",
            "hands" to hands,
        ) + (recognition?.let { mapOf("recognition" to it) } ?: emptyMap())

        mainHandler.post {
            if (running && !disposed) {
                overlayView.setHands(
                    hands.map { hand ->
                        @Suppress("UNCHECKED_CAST")
                        val points = hand["landmarks"] as List<Map<String, Double>>
                        points.map { point ->
                            point.getValue("x").toFloat() to point.getValue("y").toFloat()
                        }
                    },
                    input.width,
                    input.height,
                )
                SignLandmarkEventSink.emit(payload)
            }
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
