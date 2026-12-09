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
          if (call.method == 'consumePendingSync') {
            return <String, dynamic>{
              'hasPendingState': true,
              'stopped': false,
              'isRunning': true,
              'sessionIndex': 1,
              'timeLeftSeconds': 280,
              'totalDurationSeconds': 300,
              'targetEndEpochMs': 1700000000000,
              'completedSessions': [
                {'mode': 'focus', 'minutes': 25, 'completedAt': 1699999900000},
              ],
            };
          }
          return null;
        },
      );
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PomodoroNotificationService.channel, null);
    });

    test('sync sends startOrUpdate payload with sessionId, isCountUp, queue segments, and auto-start flags',
        () async {
      await PomodoroNotificationService.sync(
        isRunning: true,
        isCountUp: true,
        sessionId: 'sess-uuid-123',
        sessionTitle: 'Deep Work',
        mode: PomodoroMode.focus,
        timeLeftSeconds: 1200,
        totalDurationSeconds: 1500,
        targetEndEpochMs: 1700001200000,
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
        autoStartBreaks: true,
        autoStartFocus: false,
        soundNotification: true,
      );

      expect(recordedCalls, hasLength(1));
      expect(recordedCalls.first.method, 'startOrUpdate');
      final args = recordedCalls.first.arguments as Map<dynamic, dynamic>;
      expect(args['isRunning'], isTrue);
      expect(args['isCountUp'], isTrue);
      expect(args['sessionId'], 'sess-uuid-123');
      expect(args['sessionTitle'], 'Deep Work');
      expect(args['mode'], 'focus');
      expect(args['timeLeftSeconds'], 1200);
      expect(args['totalDurationSeconds'], 1500);
      expect(args['targetEndEpochMs'], 1700001200000);
      expect(args['progressMode'], 'queue');
      expect(args['queueModes'], ['focus', 'short_break']);
      expect(args['queueDurations'], [1500, 300]);
      expect(args['autoStartBreaks'], isTrue);
      expect(args['autoStartFocus'], isFalse);
      expect(args['soundNotification'], isTrue);
    });

    test('ackCompletedSessions invokes ackCompletedSessions with session IDs',
        () async {
      await PomodoroNotificationService.ackCompletedSessions(['s1', 's2']);
      expect(recordedCalls, hasLength(1));
      expect(recordedCalls.first.method, 'ackCompletedSessions');
      expect(recordedCalls.first.arguments, ['s1', 's2']);
    });

    test('cancel invokes cancel method on channel', () async {
      await PomodoroNotificationService.cancel();
      expect(recordedCalls, hasLength(1));
      expect(recordedCalls.first.method, 'cancel');
    });

    test('consumePendingSync normalizes native sync payload', () async {
      final sync = await PomodoroNotificationService.consumePendingSync();
      expect(sync, isNotNull);
      expect(sync!['hasPendingState'], isTrue);
      expect(sync['sessionIndex'], 1);
      expect((sync['completedSessions'] as List).length, 1);
    });

    test('dispatches onNativeStateChanged to registered callback', () async {
      Map<String, dynamic>? received;
      PomodoroNotificationService.init(
        onNativeStateChanged: (state) => received = state,
      );

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const codec = StandardMethodCodec();

      await messenger.handlePlatformMessage(
        PomodoroNotificationService.channel.name,
        codec.encodeMethodCall(
          const MethodCall('onNativeStateChanged', {
            'isRunning': false,
            'sessionIndex': 1,
            'stopped': false,
          }),
        ),
        (_) {},
      );

      expect(received, isNotNull);
      expect(received!['isRunning'], isFalse);
      expect(received!['sessionIndex'], 1);
    });
  });
}
