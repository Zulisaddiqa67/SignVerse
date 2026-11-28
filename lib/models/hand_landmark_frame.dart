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
  });

  final List<DetectedHand> hands;
  final int inferenceTimeMs;
  final int imageWidth;
  final int imageHeight;
  final int timestampMs;
  final bool mirrored;
  final RecognitionPrediction? recognition;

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
  });

  final String mode;
  final String status;
  final String? urduLabel;
  final String? englishLabel;
  final double? confidence;
  final int? collectedFrames;
  final int? requiredFrames;
  final String? message;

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
    );
  }
}
