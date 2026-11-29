import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/pages/settings/components/appearance_section.dart';
import 'package:zeta/providers/theme_provider.dart';
import 'package:zeta/providers/weather_provider.dart';
import 'package:zeta/services/android_window_mode_service.dart';
import 'package:zeta/services/preferences_service.dart';
import 'package:zeta/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('zeta/window_mode');

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      PreferencesService.keyWeatherEnabled: false,
      PreferencesService.keyShowWeatherInHeader: false,
    });
    await PreferencesService.instance.init();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    AndroidWindowModeService.instance.topSafeAreaOverrideDp.value = null;
  });

  test('resolveTopSafeAreaDp handles auto, off, and custom modes', () {
    expect(
      AndroidWindowModeService.resolveTopSafeAreaDp(
        mode: 'auto',
        customDp: 40,
        autoOverrideDp: 80.0,
      ),
      80.0,
    );
    expect(
      AndroidWindowModeService.resolveTopSafeAreaDp(
        mode: 'auto',
        customDp: 40,
        autoOverrideDp: null,
      ),
      isNull,
    );
    expect(
      AndroidWindowModeService.resolveTopSafeAreaDp(
        mode: 'off',
        customDp: 40,
        autoOverrideDp: 80.0,
      ),
      0.0,
    );
    expect(
      AndroidWindowModeService.resolveTopSafeAreaDp(
        mode: 'custom',
        customDp: 40,
        autoOverrideDp: 80.0,
      ),
      40.0,
    );
    expect(
      AndroidWindowModeService.resolveTopSafeAreaDp(
        mode: 'custom',
        customDp: 120,
        autoOverrideDp: 80.0,
      ),
      80.0,
    );
  });

  test('ThemeProvider persists topSafeAreaMode and customTopSafeArea', () async {
    final provider = ThemeProvider(weatherProvider: WeatherProvider());
    await Future<void>.delayed(Duration.zero);

    expect(provider.topSafeAreaMode, 'auto');
    expect(provider.customTopSafeArea, 40);

    provider.setTopSafeAreaMode('custom');
    provider.setCustomTopSafeArea(36);
    await Future<void>.delayed(Duration.zero);

    expect(provider.topSafeAreaMode, 'custom');
    expect(provider.customTopSafeArea, 36);
    expect(
      PreferencesService.instance.prefs.getString('zeta_top_safe_area_mode'),
      'custom',
    );
    expect(
      PreferencesService.instance.prefs.getInt('zeta_custom_top_safe_area'),
      36,
    );

    provider.setCustomTopSafeArea(999);
    expect(provider.customTopSafeArea, 80);

    provider.setTopSafeAreaMode('invalid');
    expect(provider.topSafeAreaMode, 'custom');

    provider.resetDefaults();
    expect(provider.topSafeAreaMode, 'auto');
    expect(provider.customTopSafeArea, 40);
  });

  testWidgets(
      'AppearanceSection toggles Top Safe Area mode and shows custom height slider',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final weatherProvider = WeatherProvider();
    final themeProvider = ThemeProvider(weatherProvider: weatherProvider);
    addTearDown(() {
      themeProvider.dispose();
      weatherProvider.dispose();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: themeProvider,
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF6750A4)),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: AppearanceSection(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Window & Safe Area'), findsOneWidget);
    expect(find.text('Top Safe Area'), findsOneWidget);
    expect(find.text('Top Safe Area Height'), findsNothing);

    await tester.tap(find.text('Custom').hitTestable().last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(themeProvider.topSafeAreaMode, 'custom');
    expect(find.text('Top Safe Area Height'), findsOneWidget);
    expect(find.text('40 dp'), findsOneWidget);

    await tester.tap(find.text('Off').hitTestable().last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(themeProvider.topSafeAreaMode, 'off');
    expect(find.text('Top Safe Area Height'), findsNothing);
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

    expect(
      AndroidWindowModeService.instance.topSafeAreaOverrideDp.value,
      isNull,
    );
    final restoredContext = tester.element(find.byType(SafeArea));
    expect(MediaQuery.paddingOf(restoredContext).top, 72.0);
  });
}
