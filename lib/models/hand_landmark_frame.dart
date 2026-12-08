class HandPoint {
  const HandPoint({required this.x, required this.y, required this.z});

  final double x;
  final double y;
  final double z;

  factory HandPoint.fromJson(Map<String, dynamic> json) {
    return HandPoint(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      z: (json['z'] as num).toDouble(),
    );
  }
}

class DetectedHand {
  const DetectedHand({
    required this.handedness,
    required this.handednessScore,
    required this.landmarks,
  });

  final String handedness;
  final double handednessScore;
  final List<HandPoint> landmarks;

  factory DetectedHand.fromJson(Map<String, dynamic> json) {
    final rawLandmarks = json['landmarks'] as List<dynamic>? ?? const [];
    return DetectedHand(
      handedness: json['handedness'] as String? ?? 'Hand',
      handednessScore: (json['handednessScore'] as num?)?.toDouble() ?? 0,
      landmarks: rawLandmarks
          .whereType<Map<Object?, Object?>>()
          .map(
            (point) => HandPoint.fromJson(
              point.map((key, value) => MapEntry(key.toString(), value)),
            ),
          )
          .toList(),
    );
  }
}

class HandLandmarkFrame {
  const HandLandmarkFrame({
    required this.hands,
    required this.inferenceTimeMs,
    required this.imageWidth,
    required this.imageHeight,
    required this.timestampMs,
    required this.mirrored,
    this.recognition,
    this.recordingFrames,
  });

  final List<DetectedHand> hands;
  final int inferenceTimeMs;
  final int imageWidth;
  final int imageHeight;
  final int timestampMs;
  final bool mirrored;
  final RecognitionPrediction? recognition;

  /// Frames captured so far while a data-collection take is running.
  final int? recordingFrames;

  factory HandLandmarkFrame.fromJson(Map<Object?, Object?> json) {
    final normalized = json.map(
      (key, value) => MapEntry(key.toString(), value),
    );
    final rawHands = normalized['hands'] as List<dynamic>? ?? const [];
    return HandLandmarkFrame(
      hands: rawHands
          .whereType<Map<Object?, Object?>>()
          .map(
            (hand) => DetectedHand.fromJson(
              hand.map((key, value) => MapEntry(key.toString(), value)),
            ),
          )
          .toList(),
      inferenceTimeMs: (normalized['inferenceTimeMs'] as num?)?.toInt() ?? 0,
      imageWidth: (normalized['imageWidth'] as num?)?.toInt() ?? 0,
      imageHeight: (normalized['imageHeight'] as num?)?.toInt() ?? 0,
      timestampMs: (normalized['timestampMs'] as num?)?.toInt() ?? 0,
      mirrored: normalized['mirrored'] as bool? ?? false,
      recognition: normalized['recognition'] is Map
          ? RecognitionPrediction.fromJson(
              (normalized['recognition'] as Map).map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : null,
      recordingFrames: (normalized['recordingFrames'] as num?)?.toInt(),
    );
  }
}

class RecognitionPrediction {
  const RecognitionPrediction({
    required this.mode,
    required this.status,
    this.urduLabel,
    this.englishLabel,
    this.confidence,
    this.collectedFrames,
    this.requiredFrames,
    this.message,
    this.classIndex,
    this.isNew = false,
    this.elapsedMs,
    this.sessionId,
    this.eventId,
    this.sentence = false,
    this.segmentEnd,
  });

  final String mode;
  final String status;
  final String? urduLabel;
  final String? englishLabel;
  final double? confidence;
  final int? collectedFrames;
  final int? requiredFrames;
  final String? message;
  final int? classIndex;

  /// True the first time a stable sign is reported (duplicate suppression is native).
  final bool isNew;

  /// Word mode: how long the current sign segment has been recorded.
  final int? elapsedMs;

  /// Native classifier instance; with [eventId] it identifies one recognized sign.
  final String? sessionId;
  final int? eventId;

  /// True when produced with sentence-mode timing.
  final bool sentence;

  /// Word segments: why the segment ended (hands_lowered, held_still, max_length).
  final String? segmentEnd;

  factory RecognitionPrediction.fromJson(Map<String, dynamic> json) {
    return RecognitionPrediction(
      mode: json['mode'] as String? ?? 'alphabet',
      status: json['status'] as String? ?? 'unknown',
      urduLabel: json['urduLabel'] as String?,
      englishLabel: json['englishLabel'] as String?,
      confidence: (json['confidence'] as num?)?.toDouble(),
      collectedFrames: (json['collectedFrames'] as num?)?.toInt(),
      requiredFrames: (json['requiredFrames'] as num?)?.toInt(),
      message: json['message'] as String?,
      classIndex: (json['classIndex'] as num?)?.toInt(),
      isNew: json['isNew'] as bool? ?? false,
      elapsedMs: (json['elapsedMs'] as num?)?.toInt(),
      sessionId: json['sessionId'] as String?,
      eventId: (json['eventId'] as num?)?.toInt(),
      sentence: json['sentence'] as bool? ?? false,
      segmentEnd: json['segmentEnd'] as String?,
    );
  }
}
