import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zeta/models/pomodoro.dart';
import 'package:zeta/services/pomodoro_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PomodoroSettings notification preferences', () {
    test('defaults to enabled and session progress mode', () {
      const settings = PomodoroSettings();
      expect(settings.progressNotificationEnabled, isTrue);
      expect(
        settings.notificationProgressMode,
        PomodoroNotificationProgressMode.session,
      );
    });

    test('round-trips through JSON with queue progress mode', () {
      const settings = PomodoroSettings(
        progressNotificationEnabled: false,
        notificationProgressMode: PomodoroNotificationProgressMode.queue,
      );
      final restored = PomodoroSettings.fromJson(settings.toJson());
      expect(restored.progressNotificationEnabled, isFalse);
      expect(
        restored.notificationProgressMode,
        PomodoroNotificationProgressMode.queue,
      );
    });
  });

  group('PomodoroNotificationService', () {
    final recordedCalls = <MethodCall>[];

    setUp(() {
      recordedCalls.clear();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        PomodoroNotificationService.channel,
        (call) async {
          recordedCalls.add(call);
          return null;
        },
      );
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PomodoroNotificationService.channel, null);
    });

    test('sync sends startOrUpdate payload with queue segments', () async {
      await PomodoroNotificationService.sync(
        isRunning: true,
        mode: PomodoroMode.focus,
        timeLeftSeconds: 1200,
        totalDurationSeconds: 1500,
        sessionIndex: 0,
        totalSessions: 2,
        progressMode: PomodoroNotificationProgressMode.queue,
        queue: const [
          PomodoroSessionItem(
            id: '1',
            mode: PomodoroMode.focus,
            label: 'Focus',
            durationMinutes: 25,
          ),
          PomodoroSessionItem(
            id: '2',
            mode: PomodoroMode.shortBreak,
            label: 'Short break',
            durationMinutes: 5,
          ),
        ],
      );

      expect(recordedCalls, hasLength(1));
      expect(recordedCalls.first.method, 'startOrUpdate');
      final args = recordedCalls.first.arguments as Map<dynamic, dynamic>;
      expect(args['isRunning'], isTrue);
      expect(args['mode'], 'focus');
      expect(args['timeLeftSeconds'], 1200);
      expect(args['totalDurationSeconds'], 1500);
      expect(args['progressMode'], 'queue');
      expect(args['queueModes'], ['focus', 'short_break']);
      expect(args['queueDurations'], [1500, 300]);
    });

    test('cancel invokes cancel method on channel', () async {
      await PomodoroNotificationService.cancel();
      expect(recordedCalls, hasLength(1));
      expect(recordedCalls.first.method, 'cancel');
    });

    test('dispatches native notification actions to registered callbacks',
        () async {
      var toggled = 0;
      var skipped = 0;
      var stopped = 0;

      PomodoroNotificationService.init(
        onToggle: () => toggled++,
        onSkip: () => skipped++,
        onStop: () => stopped++,
      );

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const codec = StandardMethodCodec();

      await messenger.handlePlatformMessage(
        PomodoroNotificationService.channel.name,
        codec.encodeMethodCall(const MethodCall('onNotificationAction', 'toggle')),
        (_) {},
      );
      await messenger.handlePlatformMessage(
        PomodoroNotificationService.channel.name,
        codec.encodeMethodCall(const MethodCall('onNotificationAction', 'skip')),
        (_) {},
      );
      await messenger.handlePlatformMessage(
        PomodoroNotificationService.channel.name,
        codec.encodeMethodCall(const MethodCall('onNotificationAction', 'stop')),
        (_) {},
      );

      expect(toggled, 1);
      expect(skipped, 1);
      expect(stopped, 1);
    });
  });
}
