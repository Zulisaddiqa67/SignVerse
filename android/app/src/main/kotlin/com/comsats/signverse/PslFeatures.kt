package com.comsats.signverse

import kotlin.math.sqrt

/**
 * Kotlin port of ai_model/preprocessing/psl_features_v2.py (schema "psl-hand-isotropic-v2").
 *
 * The models are trained on features produced by the Python code, so this file
 * must produce identical numbers. PslFeaturesTest checks it against fixtures
 * exported by ai_model/preprocessing/export_feature_fixtures.py. Change both
 * together and re-export the fixtures.
 */
internal object PslFeatures {
    const val SCHEMA = "psl-hand-isotropic-v2"
    const val LANDMARK_COUNT = 21
    const val HAND_SHAPE_FEATURES = LANDMARK_COUNT * 2
    const val HAND_SLOT_FEATURES = 1 + HAND_SHAPE_FEATURES + 2
    const val WORD_FRAME_FEATURES = HAND_SLOT_FEATURES * 2 + 2
    const val WORD_SEQUENCE_LENGTH = 32
    private const val MIN_HAND_SCALE = 1e-6

    /** 21 landmarks in isotropic image space (pixels; x right, y down). */
    class Hand(val x: DoubleArray, val y: DoubleArray) {
        init {
            require(x.size == LANDMARK_COUNT && y.size == LANDMARK_COUNT)
        }

        val scale: Double by lazy {
            var best = 0.0
            for (i in 0 until LANDMARK_COUNT) {
                val dx = x[i] - x[0]
                val dy = y[i] - y[0]
                best = maxOf(best, sqrt(dx * dx + dy * dy))
            }
            best
        }

        fun mirrored(): Hand = Hand(DoubleArray(LANDMARK_COUNT) { -x[it] }, y.copyOf())
    }

    data class FrameHands(val right: Hand?, val left: Hand?)

    /**
     * MediaPipe normalized landmarks (x0, y0, x1, y1, ...) -> isotropic pixels.
     * [mirrored] is true when the image given to MediaPipe was horizontally flipped
     * (front camera); the flip is undone to match the unmirrored training data.
     */
    fun mediapipeHand(normalizedXY: FloatArray, width: Int, height: Int, mirrored: Boolean): Hand? {
        if (normalizedXY.size != HAND_SHAPE_FEATURES || width <= 0 || height <= 0) return null
        val x = DoubleArray(LANDMARK_COUNT)
        val y = DoubleArray(LANDMARK_COUNT)
        for (i in 0 until LANDMARK_COUNT) {
            val nx = normalizedXY[i * 2].toDouble()
            val ny = normalizedXY[i * 2 + 1].toDouble()
            if (!nx.isFinite() || !ny.isFinite()) return null
            x[i] = (if (mirrored) 1.0 - nx else nx) * width
            y[i] = ny * height
        }
        return Hand(x, y)
    }

    /**
     * Right and left hand from (side, score, hand) candidates. MediaPipe
     * sometimes labels two hands as the same side; then the hands are told
     * apart by position: in unmirrored image geometry the signer's right hand
     * is the one further left (smaller wrist x). Otherwise the best-scored hand
     * per side is used.
     */
    fun assignSides(candidates: List<Triple<String, Float, Hand>>): Pair<Hand?, Hand?> {
        val ranked = candidates.sortedByDescending { it.second }.take(2)
        if (ranked.size == 2 && ranked[0].first == ranked[1].first) {
            val (a, b) = ranked[0].third to ranked[1].third
            return if (a.x[0] <= b.x[0]) a to b else b to a
        }
        val right = ranked.firstOrNull { it.first == "right" }?.third
        val left = ranked.firstOrNull { it.first == "left" }?.third
        return right to left
    }

    /** Anatomical side from MediaPipe's handedness label, which assumes a mirrored image. */
    fun correctedSide(category: String?, mirrored: Boolean): String? {
        val value = category?.trim()?.lowercase() ?: return null
        if (value != "left" && value != "right") return null
        return if (mirrored) value else if (value == "left") "right" else "left"
    }

    /** Wrist-centred hand shape divided by the largest wrist distance: x0, y0, x1, y1, ... */
    fun handShape(hand: Hand, mirrorX: Boolean = false): FloatArray? {
        val scale = hand.scale
        if (!scale.isFinite() || scale < MIN_HAND_SCALE) return null
        val shape = FloatArray(HAND_SHAPE_FEATURES)
        for (i in 0 until LANDMARK_COUNT) {
            val nx = (hand.x[i] - hand.x[0]) / scale
            shape[i * 2] = (if (mirrorX) -nx else nx).toFloat()
            shape[i * 2 + 1] = ((hand.y[i] - hand.y[0]) / scale).toFloat()
        }
        return shape
    }

    /** Alphabet model input [42]: the right hand, or the mirrored left hand if no right hand. */
    fun alphabetFeatures(right: Hand?, left: Hand?): FloatArray? = when {
        right != null -> handShape(right, mirrorX = false)
        left != null -> handShape(left, mirrorX = true)
        else -> null
    }

    /** Per-frame word features [frames][92]; see psl_features_v2.word_frame_features. */
    fun wordFrameFeatures(input: List<FrameHands>): Array<FloatArray> {
        require(input.isNotEmpty()) { "A word sign must contain at least one frame." }
        val frames = if (input.all { it.right == null } && input.any { it.left != null }) {
            input.map { FrameHands(it.left?.mirrored(), null) }
        } else {
            input
        }

        val scales = frames.flatMap { listOfNotNull(it.right, it.left) }.map { it.scale }
        require(scales.isNotEmpty()) { "A word sign contains no detected hands." }
        val signScale = median(scales)
        require(signScale >= MIN_HAND_SCALE) { "A word sign has an invalid hand scale." }

        val firstWrist = arrayOfNulls<DoubleArray>(2)
        for (side in 0..1) {
            val hand = frames.firstNotNullOfOrNull { if (side == 0) it.right else it.left }
            if (hand != null) firstWrist[side] = doubleArrayOf(hand.x[0], hand.y[0])
        }

        return Array(frames.size) { row ->
            val encoded = FloatArray(WORD_FRAME_FEATURES)
            val frame = frames[row]
            for (side in 0..1) {
                val hand = (if (side == 0) frame.right else frame.left) ?: continue
                val shape = handShape(hand) ?: continue
                val offset = side * HAND_SLOT_FEATURES
                val start = firstWrist[side]!!
                encoded[offset] = 1f
                shape.copyInto(encoded, offset + 1)
                encoded[offset + 43] = ((hand.x[0] - start[0]) / signScale).toFloat()
                encoded[offset + 44] = ((hand.y[0] - start[1]) / signScale).toFloat()
            }
            val right = frame.right
            val left = frame.left
            if (right != null && left != null) {
                encoded[90] = ((right.x[0] - left.x[0]) / signScale).toFloat()
                encoded[91] = ((right.y[0] - left.y[0]) / signScale).toFloat()
            }
            encoded
        }
    }

    /** Linear resampling onto [target] evenly spaced times (like numpy.interp). */
    fun resampleOverTime(
        sequence: Array<FloatArray>,
        times: DoubleArray,
        target: Int = WORD_SEQUENCE_LENGTH,
    ): Array<FloatArray> {
        require(sequence.isNotEmpty() && sequence.size == times.size) {
            "Sequence and times must be non-empty and aligned."
        }
        for (i in 1 until times.size) {
            require(times[i] > times[i - 1]) { "Frame times must be strictly increasing." }
        }
        val width = sequence[0].size
        if (sequence.size == 1) return Array(target) { sequence[0].copyOf() }

        val first = times.first()
        val last = times.last()
        var segment = 0
        return Array(target) { step ->
            val t = if (step == target - 1) last else first + step * (last - first) / (target - 1)
            while (segment < times.size - 2 && t > times[segment + 1]) segment++
            val t0 = times[segment]
            val t1 = times[segment + 1]
            val fraction = ((t - t0) / (t1 - t0)).coerceIn(0.0, 1.0)
            val a = sequence[segment]
            val b = sequence[segment + 1]
            FloatArray(width) { column ->
                val start = a[column].toDouble()
                (start + fraction * (b[column].toDouble() - start)).toFloat()
            }
        }
    }

    /** Word model input [32][92] for one sign segment. */
    fun wordInput(frames: List<FrameHands>, times: DoubleArray): Array<FloatArray> =
        resampleOverTime(wordFrameFeatures(frames), times)

    private fun median(values: List<Double>): Double {
        val sorted = values.sorted()
        val middle = sorted.size / 2
        return if (sorted.size % 2 == 0) (sorted[middle - 1] + sorted[middle]) / 2.0 else sorted[middle]
    }
}
