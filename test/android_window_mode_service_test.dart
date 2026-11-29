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
    AndroidWindowModeService.instance.topSafeAreaOverrideDp.value = null;
  });

  testWidgets(
      'AndroidWindowModeService preserves captionBar height and clears extra top padding',
      variant: const TargetPlatformVariant({TargetPlatform.android}),
      (tester) async {
    double? mockOverride = 40.0;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getTopSafeAreaOverrideDp') {
        return mockOverride;
      }
      return null;
    });

    await AndroidWindowModeService.instance.init();
    await AndroidWindowModeService.instance.refresh();
    expect(AndroidWindowModeService.instance.topSafeAreaOverrideDp.value, 40.0);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(1280, 800),
          padding: EdgeInsets.only(top: 72, bottom: 16),
          viewPadding: EdgeInsets.only(top: 72, bottom: 16),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ValueListenableBuilder<double?>(
            valueListenable:
                AndroidWindowModeService.instance.topSafeAreaOverrideDp,
            builder: (context, topOverride, _) {
              final baseMq = MediaQuery.of(context);
              return MediaQuery(
                data: baseMq.copyWith(
                  padding: topOverride != null
                      ? baseMq.padding.copyWith(top: topOverride)
                      : null,
                  viewPadding: topOverride != null
                      ? baseMq.viewPadding.copyWith(top: topOverride)
                      : null,
                ),
                child: SafeArea(
                  top: topOverride == null || topOverride > 0,
                  bottom: false,
                  child: const SizedBox.expand(),
                ),
              );
            },
          ),
        ),
      ),
    );

    final captionContext = tester.element(find.byType(SafeArea));
    expect(MediaQuery.paddingOf(captionContext).top, 40.0);
    expect(MediaQuery.viewPaddingOf(captionContext).top, 40.0);
    expect(MediaQuery.paddingOf(captionContext).bottom, 16.0);

    // Simulate zero caption bar (outside window frame).
    mockOverride = 0.0;
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('onWindowModeChanged', 0.0),
      ),
      (_) {},
    );
    await tester.pump();
    final zeroContext = tester.element(find.byType(SafeArea));
    expect(MediaQuery.paddingOf(zeroContext).top, 0.0);

    // Simulate leaving desktop/windowed mode (null -> restore system top padding).
    mockOverride = null;
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('onWindowModeChanged', null),
      ),
      (_) {},
    );
    await tester.pump();

    expect(AndroidWindowModeService.instance.topSafeAreaOverrideDp.value, isNull);
    final restoredContext = tester.element(find.byType(SafeArea));
    expect(MediaQuery.paddingOf(restoredContext).top, 72.0);
  });
}
