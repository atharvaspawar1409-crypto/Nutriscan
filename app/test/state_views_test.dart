import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutriscan/models/allergen_model.dart';
import 'package:nutriscan/theme/app_theme.dart';
import 'package:nutriscan/widgets/custom_button.dart';
import 'package:nutriscan/widgets/loading_widget.dart';
import 'package:nutriscan/widgets/result_card.dart';
import 'package:nutriscan/widgets/state_views.dart';

import 'helpers.dart';

Future<void> show(WidgetTester tester, Widget child) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Scaffold(body: Center(child: child))));
  await tester.runAsync(GoogleFonts.pendingFonts);
  await settle(tester);
}

void main() {
  testWidgets('loading button shows a spinner and ignores taps', (tester) async {
    var taps = 0;
    await show(tester, CustomButton(label: 'Save', loading: true, onPressed: () => taps++));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(CustomButton));
    await settle(tester);
    expect(taps, 0);
  });

  testWidgets('enabled button calls onPressed', (tester) async {
    var taps = 0;
    await show(tester, CustomButton(label: 'Save', onPressed: () => taps++));
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(taps, 1);
  });

  testWidgets('error view shows the message and retries', (tester) async {
    var retried = false;
    await show(tester, ErrorView(message: 'No internet connection.', onRetry: () => retried = true));
    expect(find.text('No internet connection.'), findsOneWidget);
    await tester.tap(find.textContaining('Try again'));
    await settle(tester);
    expect(retried, isTrue);
  });

  testWidgets('loading widget shows its message', (tester) async {
    await show(tester, const LoadingWidget(message: 'Loading your profiles'));
    expect(find.text('Loading your profiles'), findsOneWidget);
  });

  testWidgets('scan progress view lists the steps', (tester) async {
    await show(
      tester,
      const ScanProcessingView(title: 'Reading label', steps: ['Uploading', 'Reading text', 'Checking'], activeStep: 1),
    );
    expect(find.text('Reading label'), findsOneWidget);
    expect(find.text('Reading text'), findsOneWidget);
  });

  testWidgets('every status badge has an icon and text, not just colour', (tester) async {
    for (final s in ScanStatus.values) {
      await show(tester, StatusBadge(status: s));
      expect(find.byIcon(s.icon), findsOneWidget);
      expect(find.text(s.label), findsOneWidget);
    }
  });
}
