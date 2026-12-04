// Quality-indicator engine: rates, Wilson 95% CIs, status against target, funnel limits, VLAD.
import 'dart:math';
import 'models.dart';
import 'schema.dart';

class QResult {
  final num x, n;
  final double? v, lo, hi;
  const QResult(this.x, this.n, this.v, [this.lo, this.hi]);
}

(double?, double?) wilson(num x, num n) {
  if (n == 0) return (null, null);
  const z = 1.96;
  final p = x / n, d = 1 + z * z / n, c = p + z * z / (2 * n);
  final h = z * sqrt(p * (1 - p) / n + z * z / (4 * n * n));
  return (max(0.0, (c - h) / d), min(1.0, (c + h) / d));
}

QResult computeOne(QI q, List<Procedure> rows, List<Procedure> volRows, QSettings s) {
  switch (q.kind) {
    case QK.count:
      return QResult(volRows.length, volRows.length, volRows.length.toDouble());
    case QK.mean:
      final vals = rows.where((p) => q.den!(p, s)).map(q.val!).toList();
      final n = vals.length;
      if (n == 0) return const QResult(0, 0, null);
      final m = vals.reduce((a, b) => a + b) / n;
      final sd = n > 1 ? sqrt(vals.map((v) => (v - m) * (v - m)).reduce((a, b) => a + b) / (n - 1)) : 0.0;
      final h = 1.96 * sd / sqrt(n);
      return QResult(0, n, m, max(0, m - h), m + h);
    case QK.ratio:
      double x = 0, n = 0;
      for (final p in rows) {
        n += q.sumDen!(p);
        x += q.sumNum!(p);
      }
      final ci = wilson(x, n);
      return QResult(x, n, n > 0 ? x / n : null, ci.$1, ci.$2);
    case QK.prop:
    case QK.per1000:
      int x = 0, n = 0;
      for (final p in rows) {
        if (q.den!(p, s)) {
          n++;
          if (q.nm!(p, s)) x++;
        }
      }
      final mul = q.kind == QK.per1000 ? 1000.0 : 1.0;
      final ci = wilson(x, n);
      return QResult(x, n, n > 0 ? x / n * mul : null, ci.$1 == null ? null : ci.$1! * mul, ci.$2 == null ? null : ci.$2! * mul);
  }
}

Map<String, QResult> computeQI(String type, List<Procedure> rows, List<Procedure> volRows, QSettings s) =>
    {for (final q in qiDefs[type]!) q.k: computeOne(q, rows, volRows, s)};

/// Display scale: proportions as %, others raw.
double scaled(QI q, double v) => (q.kind == QK.prop || q.kind == QK.ratio) ? v * 100 : v;

enum QStatus { green, amber, watch, red, low, info }

const statusLabel = {
  QStatus.green: 'Target met',
  QStatus.amber: 'Minimum met',
  QStatus.watch: 'Above target, not significant',
  QStatus.red: 'Below standard',
  QStatus.low: 'Too few cases',
  QStatus.info: 'No target',
};

QStatus qStatus(QI q, QResult r, (num?, num?) t, QSettings s) {
  if (q.kind == QK.count) return t.$1 != null ? (r.v! >= t.$1! ? QStatus.green : QStatus.amber) : QStatus.info;
  if (r.v == null) return QStatus.low;
  final minN = ['adr', 'apc', 'ssldr'].contains(q.k) ? s.adrMinN : s.minN;
  if (r.n < minN && q.kind != QK.per1000 && !q.lower) return QStatus.low;
  if (t.$1 == null) return QStatus.info;
  final v = scaled(q, r.v!), mn = t.$1!, asp = t.$2 ?? mn;
  if (!q.lower) return v >= asp ? QStatus.green : v >= mn ? QStatus.amber : QStatus.red;
  if (v <= asp) return QStatus.green;
  if (v <= mn) return QStatus.amber;
  return (r.lo != null && scaled(q, r.lo!) <= mn) ? QStatus.watch : QStatus.red;
}

String fmtQ(QI q, double? v) {
  if (v == null) return '–';
  switch (q.kind) {
    case QK.count:
      return v.toInt().toString();
    case QK.mean:
      return q.k == 'apc' ? v.toStringAsFixed(2) : v.toStringAsFixed(1);
    case QK.per1000:
      return '${v.toStringAsFixed(1)}/1000';
    default:
      return '${(v * 100).toStringAsFixed(1)}%';
  }
}

String targetText(QI q, (num?, num?) t) {
  if (t.$1 == null) return 'track';
  final u = (q.kind == QK.prop || q.kind == QK.ratio) ? '%' : q.kind == QK.per1000 ? '/1000' : '';
  final sign = q.lower ? '≤' : '≥';
  return (t.$2 != null && t.$2 != t.$1) ? '$sign${t.$1}$u (aspire ${t.$2}$u)' : '$sign${t.$1}$u';
}

/// ADR with vs without AI (CADe) for one group: (x, n) each, eligible colonoscopies only. Observational, not randomised.
({(int, int) withAi, (int, int) withoutAi, int aiCases, int all, double? alertsPerCase}) adrByAi(List<Procedure> rows, QSettings s) {
  final adr = qiDefs['colon']!.firstWhere((q) => q.k == 'adr');
  final el = rows.where((p) => adr.den!(p, s)).toList();
  (int, int) rate(Iterable<Procedure> r) => (r.where((p) => adr.nm!(p, s)).length, r.length);
  final logged = rows.where((p) => ((p.ai['activeSecs'] as num?) ?? 0) > 0).toList();
  return (
    withAi: rate(el.where((p) => fs(p, 'cade') == 'yes')),
    withoutAi: rate(el.where((p) => fs(p, 'cade') != 'yes')),
    aiCases: rows.where((p) => fs(p, 'cade') == 'yes').length,
    all: rows.length,
    alertsPerCase: logged.isEmpty ? null : logged.map((p) => (p.ai['alerts'] as num?) ?? 0).reduce((a, b) => a + b) / logged.length,
  );
}

/// Funnel-plot limits around the unit rate p0 for n cases at z (1.96 = 95%, 3.09 = 99.8%).
(double, double) funnelLimits(double p0, num n, double z) {
  final se = sqrt(max(p0 * (1 - p0), 1e-6) / n);
  return (p0 - z * se, p0 + z * se);
}

/// VLAD: cumulative observed minus expected (target) successes, case by case.
List<double> vlad(QI q, List<Procedure> rows, double p0, QSettings s) {
  final cases = rows.where((p) => q.den!(p, s)).toList()..sort((a, b) => a.date.compareTo(b.date));
  double y = 0;
  final out = <double>[0];
  for (final p in cases) {
    y += (q.nm!(p, s) ? 1 : 0) - p0;
    out.add(y);
  }
  return out;
}
