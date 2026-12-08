import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/models/hand_landmark_frame.dart';

void main() {
  test('parses normalized landmarks and handedness from the native stream', () {
    final frame = HandLandmarkFrame.fromJson({
      'hands': [
        {
          'handedness': 'Left',
          'handednessScore': 0.97,
          'landmarks': [
            {'x': 0.25, 'y': 0.5, 'z': -0.1},
          ],
        },
      ],
      'inferenceTimeMs': 18,
      'imageWidth': 640,
      'imageHeight': 480,
      'timestampMs': 1000,
      'mirrored': true,
    });

    expect(frame.hands, hasLength(1));
    expect(frame.hands.single.handedness, 'Left');
    expect(frame.hands.single.handednessScore, 0.97);
    expect(frame.hands.single.landmarks.single.x, 0.25);
    expect(frame.hands.single.landmarks.single.y, 0.5);
    expect(frame.hands.single.landmarks.single.z, -0.1);
    expect(frame.mirrored, isTrue);
    expect(frame.inferenceTimeMs, 18);
  });

  test('parses native PSL recognition output without inventing labels', () {
    final frame = HandLandmarkFrame.fromJson({
      'hands': const [],
      'inferenceTimeMs': 18,
      'imageWidth': 640,
      'imageHeight': 480,
      'timestampMs': 1000,
      'mirrored': true,
      'recognition': {
        'mode': 'word',
        'status': 'recognized',
        'urduLabel': 'شکریہ',
        'englishLabel': 'thanks',
        'confidence': 0.81,
      },
    });

    expect(frame.recognition?.mode, 'word');
    expect(frame.recognition?.status, 'recognized');
    expect(frame.recognition?.urduLabel, 'شکریہ');
    expect(frame.recognition?.englishLabel, 'thanks');
    expect(frame.recognition?.confidence, 0.81);
  });

  test('parses the v2 native payload without landmark arrays', () {
    final frame = HandLandmarkFrame.fromJson({
      'hands': [
        {'handedness': 'Right', 'handednessScore': 0.93},
      ],
      'inferenceTimeMs': 21,
      'imageWidth': 480,
      'imageHeight': 640,
      'timestampMs': 2000,
      'mirrored': true,
      'recognition': {
        'mode': 'alphabet',
        'status': 'recognized',
        'urduLabel': 'ب',
        'englishLabel': 'Bay',
        'confidence': 0.91,
        'classIndex': 2,
        'isNew': true,
      },
    });

    expect(frame.hands.single.handedness, 'Right');
    expect(frame.hands.single.landmarks, isEmpty);
    expect(frame.recognition?.isNew, isTrue);
    expect(frame.recognition?.classIndex, 2);
    expect(frame.recognition?.englishLabel, 'Bay');

    final collecting = RecognitionPrediction.fromJson({
      'mode': 'word',
      'status': 'collecting',
      'elapsedMs': 1250,
      'collectedFrames': 30,
    });
    expect(collecting.isNew, isFalse);
    expect(collecting.elapsedMs, 1250);
    expect(collecting.urduLabel, isNull);
  });
}
