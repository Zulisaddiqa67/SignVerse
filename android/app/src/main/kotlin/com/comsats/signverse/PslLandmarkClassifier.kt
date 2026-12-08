package com.comsats.signverse

import android.content.Context
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarkerResult
import org.json.JSONObject
import org.tensorflow.lite.Interpreter
import java.io.Closeable
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID

/**
 * Runs the v2 PSL models on MediaPipe hand landmarks.
 *
 * Features come from [PslFeatures], the Kotlin port of the Python training
 * features. Recognition statuses sent to Flutter:
 *  - no_hand_detected   no usable hand in view (no prediction is shown)
 *  - analyzing          hand visible, prediction not yet stable or confident
 *  - not_recognized     hand visible but no confident, stable prediction for a while
 *  - recognized         stable confident prediction (isNew = first time for this sign)
 *  - collecting         word mode: a sign segment is being recorded
 *  - model_error        inference failed
 */
internal class PslLandmarkClassifier(context: Context) : Closeable {
    private val appContext = context.applicationContext
    private val config = readJsonAsset("recognition_config.json")
    private val alphabetLabels = readLabels("alphabet_labels.json")
    private val wordLabels = readLabels("word_labels.json")
    private val alphabetInterpreter = createInterpreter("psl_alphabet_model.tflite", alphabetLabels.size)
    private val wordInterpreter = createInterpreter("psl_word_model.tflite", wordLabels.size)

    private val alphabetThreshold = config.optDouble("alphabet_confidence_threshold", 0.7).toFloat()
    private val wordThreshold = config.optDouble("word_confidence_threshold", 0.7).toFloat()
    private val smoothingTarget = config.optInt("alphabet_smoothing_predictions", 3).coerceAtLeast(1)
    private val unrecognizedAfter = config.optInt("alphabet_unrecognized_after_predictions", 6).coerceAtLeast(1)
    private val minSegmentMs = config.optLong("word_min_segment_ms", 400L)
    private val maxSegmentMs = config.optLong("word_max_segment_ms", 6000L)
    private val segmentEndAfterNoHandMs = config.optLong("word_end_after_no_hand_ms", 450L)
    private val minSegmentHandFrames = config.optInt("word_min_hand_frames", 6)
    val inferenceIntervalMs: Long = config.optLong("inference_interval_ms", 150L).coerceAtLeast(1L)

    // Sentence mode settings (sentence_config.json is optional; defaults below).
    private val sentenceConfig = readOptionalJsonAsset("sentence_config.json")
    private val sentenceSmoothingTarget =
        sentenceConfig.optInt("alphabet_smoothing_predictions", 5).coerceAtLeast(1)
    private val sentenceStillWindowMs = sentenceConfig.optLong("word_still_window_ms", 400L)
    private val sentenceStillThreshold = sentenceConfig.optDouble("word_still_threshold", 0.12)

    private val alphabetInput = arrayOf(FloatArray(PslFeatures.HAND_SHAPE_FEATURES))
    private val alphabetOutput = arrayOf(FloatArray(alphabetLabels.size))
    private val wordOutput = arrayOf(FloatArray(wordLabels.size))

    private var mode = "alphabet"
    private var sentenceMode = false

    /** Event ids restart with each classifier instance; Flutter dedupes on (sessionId, eventId). */
    private val sessionId = UUID.randomUUID().toString()
    private var eventCounter = 0L

    // Alphabet stability state.
    private val recentPredictions = ArrayDeque<Prediction>()
    private var unconfidentStreak = 0
    private var lastAlphabetInferenceMs = -1L
    private var lastAlphabetStatus: Map<String, Any?> = status("no_hand_detected")
    private var announcedAlphabetIndex: Int? = null
    private var announcedAlphabetEventId = 0L

    // Word segmentation (see SignSegmenter).
    private var segmenter = createSegmenter()

    init {
        require(config.optString("feature_schema") == PslFeatures.SCHEMA) {
            "recognition_config.json is for feature schema '${config.optString("feature_schema")}', " +
                "but the app implements '${PslFeatures.SCHEMA}'. Copy the matching models/v2 assets."
        }
    }

    /**
     * [sentence] = true is used by the sentence builder: letters need a longer
     * stable hold, and a word also ends when the hands are held still.
     */
    @Synchronized
    fun setMode(value: String, sentence: Boolean = false) {
        require(value == "alphabet" || value == "word") { "Recognition mode must be 'alphabet' or 'word'." }
        if (mode != value || sentenceMode != sentence) {
            mode = value
            sentenceMode = sentence
            segmenter = createSegmenter()
            clear()
        }
    }

    @Synchronized
    fun clear() {
        recentPredictions.clear()
        unconfidentStreak = 0
        lastAlphabetInferenceMs = -1L
        lastAlphabetStatus = status("no_hand_detected")
        announcedAlphabetIndex = null
        segmenter.reset()
    }

    private fun createSegmenter() = SignSegmenter(
        minSegmentMs = minSegmentMs,
        maxSegmentMs = maxSegmentMs,
        endAfterNoHandMs = segmentEndAfterNoHandMs,
        minHandFrames = minSegmentHandFrames,
        endOnStillness = sentenceMode,
        stillWindowMs = sentenceStillWindowMs,
        stillThreshold = sentenceStillThreshold,
    )

    /** Called for every MediaPipe result; returns the current recognition status. */
    @Synchronized
    fun recognize(
        result: HandLandmarkerResult,
        mirrored: Boolean,
        imageWidth: Int,
        imageHeight: Int,
        timestampMs: Long,
    ): Map<String, Any?> = try {
        val hands = prepareHands(result, mirrored, imageWidth, imageHeight)
        if (mode == "alphabet") recognizeAlphabet(hands, timestampMs) else recognizeWord(hands, timestampMs)
    } catch (error: Exception) {
        clear()
        status("model_error", "message" to (error.message ?: error.javaClass.simpleName))
    }

    private fun recognizeAlphabet(hands: PslFeatures.FrameHands, timestampMs: Long): Map<String, Any?> {
        val features = PslFeatures.alphabetFeatures(hands.right, hands.left)
        if (features == null) {
            recentPredictions.clear()
            unconfidentStreak = 0
            announcedAlphabetIndex = null
            lastAlphabetStatus = status("no_hand_detected")
            return lastAlphabetStatus
        }
        if (lastAlphabetInferenceMs >= 0 && timestampMs - lastAlphabetInferenceMs < inferenceIntervalMs) {
            return lastAlphabetStatus
        }
        lastAlphabetInferenceMs = timestampMs

        features.copyInto(alphabetInput[0])
        alphabetInterpreter.run(alphabetInput, alphabetOutput)
        val prediction = topPrediction(alphabetOutput[0])
        val requiredStable = if (sentenceMode) sentenceSmoothingTarget else smoothingTarget

        if (prediction.confidence < alphabetThreshold) {
            recentPredictions.clear()
            unconfidentStreak++
            lastAlphabetStatus = if (unconfidentStreak >= unrecognizedAfter) {
                announcedAlphabetIndex = null
                status("not_recognized", "confidence" to prediction.confidence.toDouble())
            } else {
                status("analyzing", "confidence" to prediction.confidence.toDouble())
            }
            return lastAlphabetStatus
        }
        unconfidentStreak = 0
        if (recentPredictions.lastOrNull()?.index != prediction.index) recentPredictions.clear()
        recentPredictions.addLast(prediction)
        while (recentPredictions.size > requiredStable) recentPredictions.removeFirst()
        if (recentPredictions.size < requiredStable) {
            lastAlphabetStatus = status(
                "analyzing",
                "confidence" to prediction.confidence.toDouble(),
                "stablePredictions" to recentPredictions.size,
                "requiredPredictions" to requiredStable,
            )
            return lastAlphabetStatus
        }
        val isNew = announcedAlphabetIndex != prediction.index
        if (isNew) announcedAlphabetEventId = ++eventCounter
        announcedAlphabetIndex = prediction.index
        lastAlphabetStatus = recognized(
            alphabetLabels[prediction.index],
            prediction.index,
            recentPredictions.map { it.confidence }.average(),
            isNew,
            announcedAlphabetEventId,
        )
        return lastAlphabetStatus
    }

    /**
     * A word is one segment from SignSegmenter. The whole segment is resampled
     * to 32 steps, exactly like each training recording.
     */
    private fun recognizeWord(hands: PslFeatures.FrameHands, timestampMs: Long): Map<String, Any?> =
        when (val event = segmenter.add(hands, timestampMs)) {
            is SignSegmenter.Event.NoHand -> status("no_hand_detected")
            is SignSegmenter.Event.Waiting -> status("analyzing", "message" to event.message)
            is SignSegmenter.Event.Collecting -> status(
                "collecting",
                "elapsedMs" to event.elapsedMs,
                "collectedFrames" to event.handFrames,
            )
            is SignSegmenter.Event.TooShort -> status("not_recognized", "message" to event.reason)
            is SignSegmenter.Event.Completed -> classifySegment(event)
        }

    private fun classifySegment(segment: SignSegmenter.Event.Completed): Map<String, Any?> {
        val input = arrayOf(PslFeatures.wordInput(segment.frames, segment.times))
        wordInterpreter.run(input, wordOutput)
        val prediction = topPrediction(wordOutput[0])
        if (prediction.confidence < wordThreshold) {
            return status(
                "not_recognized",
                "confidence" to prediction.confidence.toDouble(),
                "segmentEnd" to segment.reason,
            )
        }
        return recognized(
            wordLabels[prediction.index],
            prediction.index,
            prediction.confidence.toDouble(),
            true,
            ++eventCounter,
        ) + ("segmentEnd" to segment.reason)
    }

    /** One hand per anatomical side; if MediaPipe labels both hands the same, the more confident one wins. */
    private fun prepareHands(
        result: HandLandmarkerResult,
        mirrored: Boolean,
        imageWidth: Int,
        imageHeight: Int,
    ): PslFeatures.FrameHands {
        val candidates = ArrayList<Triple<String, Float, PslFeatures.Hand>>(2)
        result.landmarks().forEachIndexed { index, landmarks ->
            val category = result.handedness().getOrNull(index)?.firstOrNull()
            val side = PslFeatures.correctedSide(category?.categoryName(), mirrored) ?: return@forEachIndexed
            if (landmarks.size != PslFeatures.LANDMARK_COUNT) return@forEachIndexed
            val normalized = FloatArray(PslFeatures.HAND_SHAPE_FEATURES)
            landmarks.forEachIndexed { point, landmark ->
                normalized[point * 2] = landmark.x()
                normalized[point * 2 + 1] = landmark.y()
            }
            val hand = PslFeatures.mediapipeHand(normalized, imageWidth, imageHeight, mirrored)
                ?: return@forEachIndexed
            candidates.add(Triple(side, category?.score() ?: 0f, hand))
        }
        val (right, left) = PslFeatures.assignSides(candidates)
        return PslFeatures.FrameHands(right, left)
    }

    private fun topPrediction(probabilities: FloatArray): Prediction {
        var best = 0
        for (i in probabilities.indices) if (probabilities[i] > probabilities[best]) best = i
        val confidence = probabilities[best]
        require(confidence.isFinite()) { "Model returned a non-finite score." }
        return Prediction(best, confidence)
    }

    private fun recognized(label: Label, index: Int, confidence: Double, isNew: Boolean, eventId: Long) = mapOf(
        "mode" to mode,
        "status" to "recognized",
        "urduLabel" to label.urdu,
        "englishLabel" to label.english,
        "confidence" to confidence,
        "classIndex" to index,
        "isNew" to isNew,
        "eventId" to eventId,
        "sessionId" to sessionId,
        "sentence" to sentenceMode,
    )

    private fun status(value: String, vararg extra: Pair<String, Any?>): Map<String, Any?> =
        mapOf("mode" to mode, "status" to value) + extra

    private fun readLabels(name: String): List<Label> {
        val json = readJsonAsset(name)
        require(json.optString("feature_schema") == PslFeatures.SCHEMA) {
            "$name does not match feature schema ${PslFeatures.SCHEMA}."
        }
        val classes = json.getJSONArray("classes")
        return List(classes.length()) { index ->
            val item = classes.getJSONObject(index)
            require(item.getInt("index") == index) { "$name class order is invalid at $index." }
            Label(item.getString("urdu_label"), item.getString("english_label"))
        }
    }

    private fun readJsonAsset(name: String): JSONObject =
        JSONObject(appContext.assets.open(name).bufferedReader().use { it.readText() })

    private fun readOptionalJsonAsset(name: String): JSONObject = try {
        readJsonAsset(name)
    } catch (_: java.io.FileNotFoundException) {
        JSONObject()
    }

    private fun createInterpreter(assetName: String, classCount: Int): Interpreter {
        val bytes = appContext.assets.open(assetName).use { it.readBytes() }
        val model = ByteBuffer.allocateDirect(bytes.size).order(ByteOrder.nativeOrder()).apply {
            put(bytes)
            rewind()
        }
        val interpreter = Interpreter(model, Interpreter.Options().setNumThreads(2))
        val outputShape = interpreter.getOutputTensor(0).shape()
        require(outputShape.last() == classCount) {
            "$assetName outputs ${outputShape.last()} classes but its label file has $classCount."
        }
        return interpreter
    }

    @Synchronized
    override fun close() {
        alphabetInterpreter.close()
        wordInterpreter.close()
        clear()
    }

    private data class Prediction(val index: Int, val confidence: Float)

    private data class Label(val urdu: String, val english: String)
}
