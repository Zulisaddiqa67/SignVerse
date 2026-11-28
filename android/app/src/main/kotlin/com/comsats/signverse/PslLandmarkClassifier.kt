package com.comsats.signverse

import android.content.Context
import org.json.JSONObject
import org.tensorflow.lite.Interpreter
import java.io.Closeable
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs

internal class PslLandmarkClassifier(context: Context) : Closeable {
    private val appContext = context.applicationContext
    private val config = JSONObject(
        appContext.assets.open("recognition_config.json").bufferedReader().use { it.readText() },
    )
    private val alphabetLabels = readAlphabetLabels()
    private val wordLabels = readWordLabels()
    private val alphabetInterpreter = createInterpreter("psl_alphabet_model.tflite")
    private val wordInterpreter = createInterpreter("psl_word_model.tflite")
    private val wordFrames = ArrayDeque<FrameHands>()
    private val smoothedPredictions = ArrayDeque<Pair<Int, Float>>()
    private var mode = "alphabet"
    private var emptyHandFrames = 0
    private var wordFramesSinceInference = 0
    val inferenceIntervalMs: Int =
        config.optInt("inference_interval_ms", 200).coerceAtLeast(1)

    @Synchronized
    fun setMode(value: String) {
        require(value == "alphabet" || value == "word") {
            "Recognition mode must be 'alphabet' or 'word'."
        }
        if (mode != value) {
            mode = value
            clear()
        }
    }

    @Synchronized
    fun clear() {
        wordFrames.clear()
        smoothedPredictions.clear()
        emptyHandFrames = 0
        wordFramesSinceInference = 0
    }

    @Synchronized
    fun recognize(
        result: com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarkerResult,
        mirrored: Boolean,
    ): Map<String, Any?> {
        val frameHands = prepareHands(result, mirrored)
        val anyHand = frameHands.right != null || frameHands.left != null
        if (!anyHand) {
            emptyHandFrames++
            if (mode == "alphabet") smoothedPredictions.clear()
            if (emptyHandFrames >= 4) clear()
        } else {
            emptyHandFrames = 0
        }

        return if (mode == "alphabet") {
            recognizeAlphabet(frameHands.right)
        } else {
            recognizeWord(frameHands, anyHand)
        }
    }

    private fun recognizeAlphabet(hand: PreparedHand?): Map<String, Any?> {
        if (hand == null) return status("no_hand_detected")
        val input = arrayOf(hand.normalizedXY)
        val output = arrayOf(FloatArray(alphabetLabels.size))
        alphabetInterpreter.run(input, output)
        return makePrediction(output[0], alphabetLabels, "alphabet")
    }

    private fun recognizeWord(
        frame: FrameHands,
        anyHand: Boolean,
    ): Map<String, Any?> {
        wordFrames.addLast(frame)
        while (wordFrames.size > WORD_SEQUENCE_LENGTH) wordFrames.removeFirst()
        if (wordFrames.size < WORD_SEQUENCE_LENGTH) {
            return status(
                if (anyHand) "warming_up" else "no_hand_detected",
                "collectedFrames" to wordFrames.size,
                "requiredFrames" to WORD_SEQUENCE_LENGTH,
            )
        }

        wordFramesSinceInference++
        val stride = config.optInt("word_inference_stride", 8).coerceAtLeast(1)
        if (wordFramesSinceInference < stride) {
            return status("warming_up", "collectedFrames" to WORD_SEQUENCE_LENGTH)
        }
        wordFramesSinceInference = 0

        val features = wordSequenceFeatures(wordFrames.toList())
        val input = arrayOf(features)
        val output = arrayOf(FloatArray(wordLabels.size))
        wordInterpreter.run(input, output)
        return makePrediction(output[0], wordLabels, "word")
    }

    private fun makePrediction(
        probabilities: FloatArray,
        labels: List<Label>,
        predictionMode: String,
    ): Map<String, Any?> {
        val predictedIndex = probabilities.indices.maxByOrNull { probabilities[it] }
            ?: return status("unknown")
        val confidence = probabilities[predictedIndex]
        val threshold = config.optDouble("confidence_threshold", 0.65).toFloat()
        if (!confidence.isFinite() || confidence < threshold) {
            smoothedPredictions.clear()
            return status("unknown", "confidence" to confidence.toDouble())
        }

        if (smoothedPredictions.lastOrNull()?.first != predictedIndex) {
            smoothedPredictions.clear()
        }
        smoothedPredictions.addLast(predictedIndex to confidence)
        val smoothingTarget = if (predictionMode == "alphabet") {
            config.optInt("alphabet_smoothing_predictions", 3)
        } else {
            config.optInt("word_smoothing_predictions", 2)
        }.coerceAtLeast(1)
        while (smoothedPredictions.size > smoothingTarget) {
            smoothedPredictions.removeFirst()
        }
        if (smoothedPredictions.size < smoothingTarget) {
            return status(
                "stabilizing",
                "confidence" to confidence.toDouble(),
                "stablePredictions" to smoothedPredictions.size,
                "requiredPredictions" to smoothingTarget,
            )
        }

        val averageConfidence = smoothedPredictions.map { it.second }.average()
        val label = labels[predictedIndex]
        return mapOf(
            "mode" to predictionMode,
            "status" to "recognized",
            "urduLabel" to label.urdu,
            "englishLabel" to label.english,
            "confidence" to averageConfidence,
            "classIndex" to predictedIndex,
        )
    }

    private fun prepareHands(
        result: com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarkerResult,
        mirrored: Boolean,
    ): FrameHands {
        var right: PreparedHand? = null
        var left: PreparedHand? = null
        result.landmarks().forEachIndexed { index, landmarks ->
            val category = result.handedness()
                .getOrNull(index)
                ?.firstOrNull()
                ?.categoryName()
                ?.lowercase()
            val side = when (category) {
                "left", "right" -> if (mirrored) category else {
                    if (category == "left") "right" else "left"
                }
                else -> null
            } ?: return@forEachIndexed

            val points = landmarks.map { landmark ->
                val x = landmark.x().toDouble()
                val y = landmark.y().toDouble()
                if (mirrored) (1.0 - x) to y else x to y
            }
            val prepared = prepare(points) ?: return@forEachIndexed
            if (side == "right") right = prepared else left = prepared
        }
        return FrameHands(right, left)
    }

    private fun prepare(points: List<Pair<Double, Double>>): PreparedHand? {
        if (points.size != LANDMARK_COUNT) return null
        if (points.any { !it.first.isFinite() || !it.second.isFinite() }) return null
        val wrist = points.first()
        val centered = points.map { (x, y) -> (x - wrist.first) to (y - wrist.second) }
        val scaleX = centered.maxOf { abs(it.first) }
        val scaleY = centered.maxOf { abs(it.second) }
        if (scaleX <= 1e-8 || scaleY <= 1e-8) return null
        val normalized = FloatArray(LANDMARK_COUNT * 2)
        centered.forEachIndexed { index, point ->
            normalized[index * 2] = (point.first / scaleX).toFloat()
            normalized[index * 2 + 1] = (point.second / scaleY).toFloat()
        }
        return PreparedHand(normalized, wrist.first, wrist.second, scaleX, scaleY)
    }

    private fun wordSequenceFeatures(frames: List<FrameHands>): Array<FloatArray> {
        val visible = frames.flatMap { listOfNotNull(it.right, it.left) }
        require(visible.isNotEmpty()) { "Word input contains no detected hands." }
        val scaleX = median(visible.map { it.scaleX })
        val scaleY = median(visible.map { it.scaleY })
        require(scaleX > 1e-8 && scaleY > 1e-8) { "Word input has invalid hand scale." }
        val firstWrist = listOf(0, 1).map { sideIndex ->
            frames.firstNotNullOfOrNull { frame ->
                if (sideIndex == 0) frame.right else frame.left
            }
        }

        return frames.map { frame ->
            val right = encodeHand(frame.right, firstWrist[0], scaleX, scaleY)
            val left = encodeHand(frame.left, firstWrist[1], scaleX, scaleY)
            val interHand = if (frame.right != null && frame.left != null) {
                floatArrayOf(
                    ((frame.right.wristX - frame.left.wristX) / scaleX).toFloat(),
                    ((frame.right.wristY - frame.left.wristY) / scaleY).toFloat(),
                )
            } else {
                FloatArray(2)
            }
            right + left + interHand
        }.toTypedArray()
    }

    private fun encodeHand(
        hand: PreparedHand?,
        firstHand: PreparedHand?,
        scaleX: Double,
        scaleY: Double,
    ): FloatArray {
        if (hand == null) return FloatArray(HAND_FEATURE_COUNT)
        val start = firstHand ?: hand
        val trajectoryX = ((hand.wristX - start.wristX) / scaleX).toFloat()
        val trajectoryY = ((hand.wristY - start.wristY) / scaleY).toFloat()
        return floatArrayOf(1f) + hand.normalizedXY + floatArrayOf(trajectoryX, trajectoryY)
    }

    private fun median(values: List<Double>): Double {
        val sorted = values.sorted()
        val middle = sorted.size / 2
        return if (sorted.size % 2 == 0) {
            (sorted[middle - 1] + sorted[middle]) / 2.0
        } else {
            sorted[middle]
        }
    }

    private fun readAlphabetLabels(): List<Label> {
        val json = readJsonAsset("alphabet_labels.json")
        val values = json.getJSONArray("class_names")
        return (0 until values.length()).map { Label(values.getString(it), null) }
    }

    private fun readWordLabels(): List<Label> {
        val classes = readJsonAsset("word_labels.json").getJSONArray("classes")
        return (0 until classes.length()).map { index ->
            val item = classes.getJSONObject(index)
            Label(item.getString("urdu_label"), item.getString("english_label"))
        }
    }

    private fun readJsonAsset(name: String): JSONObject {
        return JSONObject(appContext.assets.open(name).bufferedReader().use { it.readText() })
    }

    private fun createInterpreter(assetName: String): Interpreter {
        val modelBytes = appContext.assets.open(assetName).use { it.readBytes() }
        val model = ByteBuffer.allocateDirect(modelBytes.size)
            .order(ByteOrder.nativeOrder())
            .apply {
                put(modelBytes)
                rewind()
            }
        val options = Interpreter.Options().setNumThreads(2)
        return Interpreter(model, options)
    }

    private fun status(
        value: String,
        vararg extra: Pair<String, Any?>,
    ): Map<String, Any?> {
        return mapOf("mode" to mode, "status" to value) + extra
    }

    @Synchronized
    override fun close() {
        alphabetInterpreter.close()
        wordInterpreter.close()
        clear()
    }

    private data class FrameHands(
        val right: PreparedHand?,
        val left: PreparedHand?,
    )

    private data class PreparedHand(
        val normalizedXY: FloatArray,
        val wristX: Double,
        val wristY: Double,
        val scaleX: Double,
        val scaleY: Double,
    )

    private data class Label(
        val urdu: String,
        val english: String?,
    )

    private companion object {
        const val LANDMARK_COUNT = 21
        const val HAND_FEATURE_COUNT = 45
        const val WORD_SEQUENCE_LENGTH = 32
    }
}
