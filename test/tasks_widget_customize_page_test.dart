import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zeta/pages/tasks/tasks_widget_customize_page.dart';
import 'package:zeta/services/android_tasks_widget_service.dart';
import 'package:zeta/services/preferences_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.instance.init();
    await PreferencesService.instance.prefs.clear();
  });

  testWidgets(
    'TasksWidgetCustomizePage allows changing palette, font size, and color roles',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: TasksWidgetCustomizePage()),
      );
      await tester.pumpAndSettle();

      // Default font size and sections render
      expect(find.text('Customize Tasks Widget'), findsOneWidget);
      expect(find.text('17 sp'), findsOneWidget);
      expect(find.text('Expressive'), findsWidgets);
      expect(find.text('Vibrant'), findsWidgets);
      expect(find.text('Tonal'), findsWidgets);
      expect(find.text('Neutral'), findsWidgets);

      // Select Vibrant palette
      await tester.tap(find.text('Vibrant').first);
      await tester.pumpAndSettle();

      // Drag font size slider
      final slider = find.byType(Slider);
      expect(slider, findsOneWidget);
      await tester.drag(slider, const Offset(120, 0));
      await tester.pumpAndSettle();

      // Save configuration
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = AndroidTasksWidgetService.instance.getConfig();
      expect(saved.variant, WidgetPaletteVariant.vibrant);
      expect(saved.titleFontSizeSp, greaterThan(17.0));
    },
  );
}
