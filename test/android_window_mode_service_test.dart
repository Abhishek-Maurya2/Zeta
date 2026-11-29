import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zeta/services/android_window_mode_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('zeta/window_mode');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    AndroidWindowModeService.instance.removeTopSafeArea.value = false;
  });

  testWidgets(
      'AndroidWindowModeService syncs from native channel and clears SafeArea top padding',
      variant: const TargetPlatformVariant({TargetPlatform.android}),
      (tester) async {

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'shouldRemoveTopSafeArea') {
        return true;
      }
      return null;
    });

    await AndroidWindowModeService.instance.init();
    await AndroidWindowModeService.instance.refresh();
    expect(AndroidWindowModeService.instance.removeTopSafeArea.value, isTrue);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(1280, 800),
          padding: EdgeInsets.only(top: 32, bottom: 16),
          viewPadding: EdgeInsets.only(top: 32, bottom: 16),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ValueListenableBuilder<bool>(
            valueListenable:
                AndroidWindowModeService.instance.removeTopSafeArea,
            builder: (context, removeTopSafeArea, _) {
              final baseMq = MediaQuery.of(context);
              return MediaQuery(
                data: baseMq.copyWith(
                  padding: removeTopSafeArea
                      ? baseMq.padding.copyWith(top: 0.0)
                      : null,
                  viewPadding: removeTopSafeArea
                      ? baseMq.viewPadding.copyWith(top: 0.0)
                      : null,
                ),
                child: SafeArea(
                  top: !removeTopSafeArea,
                  bottom: false,
                  child: const SizedBox.expand(),
                ),
              );
            },
          ),
        ),
      ),
    );

    final innerContext = tester.element(find.byType(SafeArea));
    expect(MediaQuery.paddingOf(innerContext).top, 0.0);
    expect(MediaQuery.viewPaddingOf(innerContext).top, 0.0);
    expect(MediaQuery.paddingOf(innerContext).bottom, 16.0);

    // Simulate leaving window mode via native push callback.
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('onWindowModeChanged', false),
      ),
      (_) {},
    );
    await tester.pump();

    expect(AndroidWindowModeService.instance.removeTopSafeArea.value, isFalse);
    final updatedContext = tester.element(find.byType(SafeArea));
    expect(MediaQuery.paddingOf(updatedContext).top, 32.0);
  });
}
