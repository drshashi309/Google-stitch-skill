import 'package:flutter_test/flutter_test.dart';
import 'package:operai_endoscopy/models.dart';
import 'package:operai_endoscopy/qi.dart';
import 'package:operai_endoscopy/schema.dart';

Procedure colon({num age = 55, String ind = 'screening', int adenomas = 0, int removed = 0, String cecum = 'yes', double wt = 9}) =>
    Procedure(type: 'colon', age: age, date: '2026-01-10', f: {
      'indication': ind, 'adenomas': adenomas, 'polyps_removed': removed, 'cecum_reached': cecum, 'withdrawal_min': wt,
      'bbps_right': 2, 'bbps_transverse': 3, 'bbps_left': 2, 'histology_pending': 'no',
    });

void main() {
  const s = QSettings();
  test('Wilson interval matches the known value for 4/10', () {
    final (lo, hi) = wilson(4, 10);
    expect(lo!, closeTo(0.168, 0.001));
    expect(hi!, closeTo(0.687, 0.001));
  });

  test('ADR counts only eligible patients aged 45+', () {
    final rows = [
      colon(adenomas: 1, removed: 1),
      colon(adenomas: 0),
      colon(age: 40, adenomas: 2, removed: 2), // too young
      colon(ind: 'therapeutic', adenomas: 1, removed: 1), // not an ADR indication
    ];
    final r = computeQI('colon', rows, rows, s)['adr']!;
    expect(r.n, 2);
    expect(r.x, 1);
    expect(r.v, 0.5);
  });

  test('Withdrawal time uses normal exams only', () {
    final rows = [colon(wt: 6), colon(wt: 10), colon(wt: 20, removed: 1, adenomas: 1)];
    expect(computeQI('colon', rows, rows, s)['wt']!.v, 8);
  });

  test('Status: too few cases below minimum n, then red/green', () {
    final q = qiDefs['colon']!.firstWhere((q) => q.k == 'cir');
    expect(qStatus(q, const QResult(10, 10, 1.0), (95, 95), s), QStatus.low);
    expect(qStatus(q, const QResult(90, 100, 0.9), (95, 95), s), QStatus.red);
    expect(qStatus(q, const QResult(97, 100, 0.97), (95, 95), s), QStatus.green);
  });

  test('AIG-AGREE economic suffix', () {
    expect(aigSuffix(3000, 3000), 'α');
    expect(aigSuffix(12000, 3000), 'β');
    expect(aigSuffix(60000, 3000), 'γ');
    expect(aigSuffix(120000, 3000), 'δ');
    expect(aigSuffix(300000, 3000), 'ε');
    expect(aigSuffix(0, 3000), '');
  });

  test('Timers fill withdrawal time and image tags fill caecal photo', () {
    final p = Procedure(type: 'colon', timers: {'cecum': 0, 'end': 9 * 60000 + 30000});
    applyTimers(p);
    expect(p.f['withdrawal_min'], 9.5);
    deriveFromImages(p, ['Ileocaecal valve', 'Appendiceal orifice']);
    expect(p.f['cecum_photo'], 'yes');
  });

  test('Procedure JSON round trip', () {
    final p = colon(adenomas: 2, removed: 2)..aes.add(AdverseEvent(type: 'Bleeding', agree: 'II', econ: 'β', cost: 9000));
    final q = Procedure.fromJson(p.toJson());
    expect(q.f['adenomas'], 2);
    expect(q.aes.single.label, 'II-β');
  });
}
