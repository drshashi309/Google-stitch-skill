// AI polyp detection inside the app, without a camera: synthetic frames → alerts → procedure log → report, CSV, quality.
// Needs a real model:  OPERAI_TEST_MODEL=/path/polyp.onnx flutter test test/cade_workflow_test.dart
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:operai_endoscopy/app_state.dart';
import 'package:operai_endoscopy/exports.dart';
import 'package:operai_endoscopy/models.dart';
import 'package:operai_endoscopy/qi.dart';
import 'package:operai_endoscopy/store.dart';
import 'cade_test.dart' show frame;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final model = Platform.environment['OPERAI_TEST_MODEL'] ?? '';

  test('ADR with vs without AI', () {
    Procedure p(String cade, int adenomas) => Procedure(type: 'colon', age: 60, f: {'indication': 'screening', 'cade': cade, 'adenomas': adenomas, 'polyps_removed': adenomas});
    final rows = [p('yes', 1), p('yes', 0), p('no', 0), p('no', 0), p('no', 1), Procedure(type: 'colon', age: 30, f: {'indication': 'screening', 'cade': 'yes'})];
    final r = adrByAi(rows, AppSettings().q);
    expect(r.withAi, (1, 2)); // the 30-year-old is not ADR-eligible
    expect(r.withoutAi, (1, 3));
    expect(r.aiCases, 3);
    expect(r.alertsPerCase, isNull);
  });

  test('live AI run is logged to the procedure', () async {
    final tmp = Directory.systemTemp.createTempSync('endo_ai');
    final store = await Store.open(dataDir: tmp.path);
    final app = AppState(store);
    final p = app.create(Procedure(type: 'colon', uhid: 'AI-1', age: 62, endoscopist: 'Dr Test', f: {'indication': 'screening'}));
    p.timers['cecum'] = DateTime.now().millisecondsSinceEpoch; // withdrawal phase
    app.open(p);

    expect(await app.ai.installModel(model), isTrue, reason: app.ai.error);
    expect(store.settings.aiModel, startsWith('models'));
    final withPolyp = frame(640, 480, polyp: [320, 240, 50, 40]), plain = frame(640, 480);
    final t0 = DateTime.now();
    // polyp visible for 0–3 s and 6–9 s: two separate alerts expected
    app.ai.grabber = () async {
      final s = DateTime.now().difference(t0).inMilliseconds / 1000;
      final on = (s < 3) || (s > 6 && s < 9);
      return (rgba: on ? withPolyp : plain, w: 640, h: 480);
    };
    await app.ai.setEnabled(true);
    await Future<void>.delayed(const Duration(seconds: 32));
    await app.ai.setEnabled(false);

    expect(p.ai['alerts'], 2);
    expect(p.ai['alertsWithdrawal'], 2);
    expect((p.ai['activeSecs'] as num), greaterThan(30));
    expect(p.f['cade'], 'yes', reason: 'set automatically after 30 s of AI use');
    expect((p.ai['events'] as List).length, 2);
    expect(p.aiSummary, contains('2 AI alerts (2 during withdrawal)'));

    // persisted in SQLite
    final again = await Store.open(dataDir: tmp.path);
    final q = again.procs.firstWhere((x) => x.id == p.id);
    expect(q.ai['alerts'], 2);
    expect(q.f['cade'], 'yes');

    final csvPath = exportType(store, 'colon', [p]);
    final csvText = File(csvPath).readAsStringSync();
    expect(csvText, contains('ai_alerts'));
    expect(csvText.split('\r\n')[1], contains(',2,2,'));
    // ignore: avoid_print
    print('AI log: ${p.ai..remove('events')} · ${app.ai.statusLine()}');
    tmp.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 2)), skip: model.isEmpty ? 'set OPERAI_TEST_MODEL to run' : false);
}
