// The AI panels render without layout errors (Settings, Quality with demo data).
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:operai_endoscopy/app_state.dart';
import 'package:operai_endoscopy/exports.dart';
import 'package:operai_endoscopy/screens/quality.dart';
import 'package:operai_endoscopy/screens/settings.dart';
import 'package:operai_endoscopy/store.dart';
import 'package:operai_endoscopy/theme.dart';

void main() {
  testWidgets('Settings and Quality show the AI panels', (tester) async {
    tester.view.physicalSize = const Size(1600, 5000);
    tester.view.devicePixelRatio = 1;
    late AppState app;
    await tester.runAsync(() async {
      final store = await Store.open(dataDir: Directory.systemTemp.createTempSync('endo_ui').path);
      for (final p in demoData(store.settings)) {
        store.save(p);
      }
      app = AppState(store);
    });
    Widget host(Widget w) => MaterialApp(theme: buildTheme(Tok.light), home: Scaffold(body: w));
    await tester.pumpWidget(host(SettingsScreen(app)));
    expect(find.text('AI polyp detection (CADe)'), findsOneWidget);
    expect(find.text('Load model (.onnx)…'), findsOneWidget);
    await tester.pumpWidget(host(QualityScreen(app)));
    await tester.pump();
    expect(find.text('AI polyp detection (CADe): ADR with and without AI'), findsOneWidget);
    expect(find.text('AI / CADe used (eligible colonoscopies)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
