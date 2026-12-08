import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/features/sign_recognition/sign_recognition_controller.dart';
import 'package:signverse/services/tts_service.dart';

import 'sentence_controller_test.dart' show FakeTtsEngine;

const methods = MethodChannel('test/camera_controls');
const events = EventChannel('com.comsats.signverse/hand_landmarks');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;
  late Map<String, Future<Object?> Function()> replies;
  MockStreamHandlerEventSink? sink;
  late SignRecognitionController controller;

  setUp(() {
    calls = [];
    replies = {};
    sink = null;
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call.method);
      final reply = replies[call.method];
      return reply == null ? null : await reply();
    });
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (_, eventSink) => sink = eventSink,
        onCancel: (_) => sink = null,
      ),
    );
    controller = SignRecognitionController(
      tts: TtsService(engine: FakeTtsEngine()),
      methodChannel: methods,
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockStreamHandler(events, null);
  });

  test(
    'start waits for the native view, then sends the mode and starts',
    () async {
      await controller.start();
      expect(calls, isEmpty);
      expect(controller.errorMessage, contains('still loading'));

      controller.onCameraViewCreated();
      await controller.start();
      expect(calls, ['setRecognitionMode', 'start']);
      expect(controller.isRunning, isTrue);
      expect(controller.isCameraBusy, isFalse);
      expect(sink, isNotNull);
    },
  );

  test('stop then start works repeatedly', () async {
    controller.onCameraViewCreated();
    for (var i = 0; i < 3; i++) {
      await controller.start();
      expect(controller.isRunning, isTrue);
      await controller.stop();
      expect(controller.isRunning, isFalse);
      expect(controller.isStopping, isFalse);
    }
    expect(calls.where((c) => c == 'start'), hasLength(3));
    expect(calls.where((c) => c == 'stop'), hasLength(3));
  });

  test(
    'a native start failure leaves the camera stopped with a readable message',
    () async {
      controller.onCameraViewCreated();
      replies['start'] = () async => throw PlatformException(
        code: 'CAMERA_BIND_ERROR',
        message: 'Camera is in use by another app.',
      );
      await controller.start();
      expect(controller.isRunning, isFalse);
      expect(controller.isStarting, isFalse);
      expect(controller.errorMessage, 'Camera is in use by another app.');
      // Retrying is possible.
      replies.remove('start');
      await controller.start();
      expect(controller.isRunning, isTrue);
    },
  );

  test(
    'a native start that never answers times out instead of locking the button',
    () async {
      controller = SignRecognitionController(
        tts: TtsService(engine: FakeTtsEngine()),
        methodChannel: methods,
        cameraOperationTimeout: const Duration(milliseconds: 50),
      );
      controller.onCameraViewCreated();
      replies['start'] = () => Completer<Object?>().future;
      await controller.start();
      expect(controller.isStarting, isFalse);
      expect(controller.isRunning, isFalse);
      expect(controller.errorMessage, contains('did not start'));
    },
  );

  test('a new camera view resets a stale "running" state', () async {
    controller.onCameraViewCreated();
    await controller.start();
    expect(controller.isRunning, isTrue);
    // Screen closed without a stop reaching native, then reopened.
    controller.onCameraViewCreated();
    expect(controller.isRunning, isFalse);
    await controller.start();
    expect(controller.isRunning, isTrue);
  });

  test('start during a stop waits for the stop to finish', () async {
    controller.onCameraViewCreated();
    await controller.start();
    final stopGate = Completer<Object?>();
    replies['stop'] = () => stopGate.future;
    final stopping = controller.stop();
    final starting = controller.start();
    await Future<void>.delayed(Duration.zero);
    expect(controller.isStopping, isTrue);
    stopGate.complete(null);
    await stopping;
    await starting;
    expect(controller.isRunning, isTrue);
    expect(calls.sublist(calls.length - 3), [
      'stop',
      'setRecognitionMode',
      'start',
    ]);
  });

  test(
    'switch camera shows progress, reports failures and keeps running',
    () async {
      controller.onCameraViewCreated();
      await controller.switchCamera();
      expect(calls, isEmpty); // not running: ignored

      await controller.start();
      final gate = Completer<Object?>();
      replies['switchCamera'] = () => gate.future;
      final switching = controller.switchCamera();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isSwitching, isTrue);
      gate.complete(null);
      await switching;
      expect(controller.isSwitching, isFalse);
      expect(controller.isRunning, isTrue);

      replies['switchCamera'] = () async => throw PlatformException(
        code: 'CAMERA_SWITCH_UNAVAILABLE',
        message: 'This device does not report an available back camera. The previous camera is still in use.',
      );
      await controller.switchCamera();
      expect(
        controller.errorMessage,
        contains('previous camera is still in use'),
      );
      expect(controller.isRunning, isTrue);
    },
  );

  test(
    'stream errors are shown without the PlatformException wrapper',
    () async {
      controller.onCameraViewCreated();
      await controller.start();
      sink!.error(code: 'CAMERA_UNAVAILABLE', message: 'No front camera.');
      await Future<void>.delayed(Duration.zero);
      expect(controller.errorMessage, 'No front camera.');
      expect(controller.isRunning, isFalse);
    },
  );

  test('a destroyed native view marks the camera stopped and not ready', () async {
    controller.onCameraViewCreated();
    await controller.start();
    sink!.error(code: 'CAMERA_VIEW_DISPOSED', message: 'The camera view was closed.');
    await Future<void>.delayed(Duration.zero);
    expect(controller.isRunning, isFalse);
    expect(controller.isViewReady, isFalse);
    expect(controller.errorMessage, isNull);
    // When the view is recreated, Start works again.
    controller.onCameraViewCreated();
    await controller.start();
    expect(controller.isRunning, isTrue);
  });

  test('leaving the screen stops the camera', () async {
    controller.onCameraViewCreated();
    await controller.start();
    await controller.onCameraViewDisposed();
    expect(calls.last, 'stop');
    expect(controller.isRunning, isFalse);
    expect(controller.isViewReady, isFalse);
  });
}
