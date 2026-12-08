package com.comsats.signverse

import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Records labelled MediaPipe hand landmarks from the live camera pipeline so
 * the group can collect more PSL training data under real app conditions.
 *
 * Only landmarks are stored (no camera images). Each take is one JSON file:
 *   <root>/<kind>/<index>_<english>/<yyyyMMdd_HHmmss_SSS>.json
 * read by ai_model/preprocessing/import_app_recordings.py.
 *
 * Pure Kotlin (no Android or MediaPipe types) so it is unit-tested on the JVM.
 */
internal class LandmarkRecorder(
    private val maxDurationMs: Long = 15_000L,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    /** One detected hand: MediaPipe category name and 21 x (x, y, z) normalized values. */
    class RecordedHand(val handedness: String, val score: Double, val landmarks: FloatArray) {
        init {
            require(landmarks.size == LANDMARK_VALUES) { "Expected $LANDMARK_VALUES landmark values." }
        }
    }

    data class Label(val kind: String, val classIndex: Int, val urdu: String, val english: String) {
        init {
            require(kind == "letter" || kind == "word") { "Label kind must be 'letter' or 'word'." }
            require(classIndex >= 0) { "classIndex must be >= 0." }
            require(urdu.isNotBlank()) { "Urdu label is required." }
        }
    }

    data class Saved(val file: File, val frames: Int, val handFrames: Int, val durationMs: Long, val truncated: Boolean)

    private class Frame(val timestampMs: Long, val hands: List<RecordedHand>)

    private var label: Label? = null
    private var root: File? = null
    private var startedAtWallMs = 0L
    private var imageWidth = 0
    private var imageHeight = 0
    private var mirrored = false
    private var device = ""
    private var truncated = false
    private val frames = ArrayList<Frame>()

    val isRecording: Boolean
        @Synchronized get() = label != null

    val frameCount: Int
        @Synchronized get() = frames.size

    @Synchronized
    fun start(root: File, label: Label, device: String = "") {
        check(this.label == null) { "A recording is already in progress." }
        this.root = root
        this.label = label
        this.device = device
        startedAtWallMs = clock()
        imageWidth = 0
        imageHeight = 0
        truncated = false
        frames.clear()
    }

    /** Adds one MediaPipe result. Returns false when not recording or the take is full. */
    @Synchronized
    fun addFrame(
        timestampMs: Long,
        imageWidth: Int,
        imageHeight: Int,
        mirrored: Boolean,
        hands: List<RecordedHand>,
    ): Boolean {
        if (label == null) return false
        if (frames.isNotEmpty()) {
            if (timestampMs <= frames.last().timestampMs) return false
            if (timestampMs - frames.first().timestampMs > maxDurationMs) {
                truncated = true
                return false
            }
            // A camera switch mid-take changes geometry; keep the take consistent.
            if (imageWidth != this.imageWidth || imageHeight != this.imageHeight || mirrored != this.mirrored) {
                return false
            }
        } else {
            this.imageWidth = imageWidth
            this.imageHeight = imageHeight
            this.mirrored = mirrored
        }
        frames.add(Frame(timestampMs, hands.toList()))
        return true
    }

    /** Ends the take and writes it. Returns null (and writes nothing) when no hand was seen. */
    @Synchronized
    fun stop(): Saved? {
        val currentLabel = label ?: return null
        val directory = File(root!!, "${currentLabel.kind}/${folderName(currentLabel)}")
        val handFrames = frames.count { it.hands.isNotEmpty() }
        val result = if (handFrames == 0) {
            null
        } else {
            directory.mkdirs()
            var file = File(directory, "${timestampName(startedAtWallMs)}.json")
            var suffix = 1
            while (file.exists()) file = File(directory, "${timestampName(startedAtWallMs)}_${suffix++}.json")
            val temp = File(directory, file.name + ".part")
            temp.writeText(toJson(), Charsets.UTF_8)
            if (!temp.renameTo(file)) {
                temp.delete()
                error("Could not save the recording to ${file.path}.")
            }
            Saved(file, frames.size, handFrames, durationMs(), truncated)
        }
        reset()
        return result
    }

    @Synchronized
    fun cancel() = reset()

    private fun reset() {
        label = null
        root = null
        frames.clear()
        truncated = false
    }

    private fun durationMs() = if (frames.isEmpty()) 0L else frames.last().timestampMs - frames.first().timestampMs

    /** The recording as JSON. Times are relative to the first frame. */
    @Synchronized
    fun toJson(): String {
        val currentLabel = checkNotNull(label) { "Not recording." }
        val origin = frames.firstOrNull()?.timestampMs ?: 0L
        val sb = StringBuilder(64 + frames.size * 1200)
        sb.append("{\n")
        sb.append("  \"format\": \"signverse-landmark-recording\",\n")
        sb.append("  \"format_version\": 1,\n")
        sb.append("  \"feature_schema\": ").append(quote(PslFeatures.SCHEMA)).append(",\n")
        sb.append("  \"label\": {\"kind\": ").append(quote(currentLabel.kind))
            .append(", \"class_index\": ").append(currentLabel.classIndex)
            .append(", \"urdu_label\": ").append(quote(currentLabel.urdu))
            .append(", \"english_label\": ").append(quote(currentLabel.english)).append("},\n")
        sb.append("  \"recorded_at_utc\": ").append(quote(isoUtc(startedAtWallMs))).append(",\n")
        sb.append("  \"device\": ").append(quote(device)).append(",\n")
        sb.append("  \"image_width\": ").append(imageWidth).append(",\n")
        sb.append("  \"image_height\": ").append(imageHeight).append(",\n")
        sb.append("  \"mirrored\": ").append(mirrored).append(",\n")
        sb.append("  \"handedness_convention\": \"MediaPipe categoryName on the image given to MediaPipe\",\n")
        sb.append("  \"landmark_format\": \"21 x [x, y, z], normalized to the image given to MediaPipe\",\n")
        sb.append("  \"truncated\": ").append(truncated).append(",\n")
        sb.append("  \"frames\": [")
        frames.forEachIndexed { i, frame ->
            sb.append(if (i == 0) "\n" else ",\n")
            sb.append("    {\"t_ms\": ").append(frame.timestampMs - origin).append(", \"hands\": [")
            frame.hands.forEachIndexed { h, hand ->
                if (h > 0) sb.append(", ")
                sb.append("{\"handedness\": ").append(quote(hand.handedness))
                    .append(", \"score\": ").append(number(hand.score))
                    .append(", \"landmarks\": [")
                for (p in 0 until LANDMARK_COUNT) {
                    if (p > 0) sb.append(", ")
                    sb.append('[')
                        .append(number(hand.landmarks[p * 3].toDouble())).append(", ")
                        .append(number(hand.landmarks[p * 3 + 1].toDouble())).append(", ")
                        .append(number(hand.landmarks[p * 3 + 2].toDouble())).append(']')
                }
                sb.append("]}")
            }
            sb.append("]}")
        }
        sb.append(if (frames.isEmpty()) "]\n" else "\n  ]\n")
        sb.append("}\n")
        return sb.toString()
    }

    companion object {
        const val LANDMARK_COUNT = 21
        const val LANDMARK_VALUES = LANDMARK_COUNT * 3

        fun folderName(label: Label): String {
            val english = label.english.lowercase(Locale.ROOT)
                .replace(Regex("[^a-z0-9]+"), "_")
                .trim('_')
                .ifEmpty { "class" }
            return String.format(Locale.ROOT, "%02d_%s", label.classIndex, english)
        }

        private fun timestampName(wallMs: Long): String =
            SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.ROOT).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }.format(Date(wallMs))

        private fun isoUtc(wallMs: Long): String =
            SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.ROOT).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }.format(Date(wallMs))

        private fun number(value: Double): String =
            if (value.isFinite()) String.format(Locale.ROOT, "%.6f", value) else "null"

        fun quote(value: String): String {
            val sb = StringBuilder(value.length + 2).append('"')
            for (c in value) {
                when {
                    c == '"' -> sb.append("\\\"")
                    c == '\\' -> sb.append("\\\\")
                    c == '\n' -> sb.append("\\n")
                    c == '\r' -> sb.append("\\r")
                    c == '\t' -> sb.append("\\t")
                    c < ' ' -> sb.append(String.format(Locale.ROOT, "\\u%04x", c.code))
                    else -> sb.append(c)
                }
            }
            return sb.append('"').toString()
        }
    }
}
