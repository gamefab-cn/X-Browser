import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:x_browser/app.dart';

void main() {
  testWidgets('First run sets PIN, lands on X Browser, and PIN unlocks vault',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const XBrowserApp());
    await tester.pumpAndSettle();

    // First run shows SetupPinScreen
    expect(find.text('欢迎使用 X Browser'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), '2580');
    await tester.enterText(fields.at(1), '2580');
    await tester.tap(find.text('完成设置并进入 X Browser'));
    await tester.pumpAndSettle();

    // Should now display X Browser disguise start page
    expect(find.text('X Browser'), findsOneWidget);
    for (final label in ['百度', '淘宝', 'IT之家', 'GitHub', 'Bing', 'Google']) {
      expect(find.text(label), findsOneWidget);
    }

    // Toggle Day / Night mode button next to the X icon
    final themeToggle = find.byKey(const Key('browser_theme_toggle'));
    expect(themeToggle, findsOneWidget);
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
    await tester.tap(themeToggle);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);

    // Entering the PIN in the browser address bar unlocks Private Space
    final addressBar = find.byKey(const Key('browser_address_input'));
    await tester.enterText(addressBar, '#2580');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('私密空间'), findsOneWidget);
    expect(find.text('伪装返回'), findsOneWidget);

    // Tapping disguise-back locks back to X Browser
    await tester.tap(find.text('伪装返回'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('X Browser'), findsOneWidget);
  });
}
