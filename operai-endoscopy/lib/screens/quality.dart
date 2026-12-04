import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../exports.dart';
import '../models.dart';
import '../qi.dart';
import '../schema.dart';
import '../theme.dart';
import '../widgets.dart';

class QualityScreen extends StatefulWidget {
  final AppState app;
  const QualityScreen(this.app, {super.key});
  @override
  State<QualityScreen> createState() => _QualityScreenState();
}

class _QualityScreenState extends State<QualityScreen> {
  String type = 'colon', site = '', endo = '', vladKey = '';
  String from = addMonths(today(), -12), to = today();

  AppState get app => widget.app;

  /// ADR with vs without AI (CADe), per endoscopist. Observational: case mix and AI use are not randomised.
  Widget _aiPanel(List<(String, List<Procedure>, List<Procedure>)> groups) {
    final t = context.tok;
    String pct((int, int) r) {
      if (r.$2 == 0) return '–';
      final ci = wilson(r.$1, r.$2);
      return '${(r.$1 / r.$2 * 100).toStringAsFixed(1)}%\n${r.$1}/${r.$2} · ${(ci.$1! * 100).toStringAsFixed(1)}–${(ci.$2! * 100).toStringAsFixed(1)}%';
    }

    return Panel(
      title: 'AI polyp detection (CADe): ADR with and without AI',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SimpleTable(
          headers: const ['Endoscopist', 'ADR with AI', 'ADR without AI', 'Difference', 'AI used', 'AI alerts per case'],
          widths: const {0: 220, 1: 170, 2: 170, 3: 130, 4: 110, 5: 150},
          numeric: const {1, 2, 3, 4, 5},
          rows: [
            for (final g in groups)
              () {
                final r = adrByAi(g.$2, app.s.q);
                final a = r.withAi, b = r.withoutAi;
                final diff = a.$2 > 0 && b.$2 > 0 ? (a.$1 / a.$2 - b.$1 / b.$2) * 100 : null;
                return <Widget>[
                  Text(g.$1),
                  Text(pct(a), textAlign: TextAlign.right),
                  Text(pct(b), textAlign: TextAlign.right),
                  Text(diff == null ? '–' : '${diff > 0 ? '+' : ''}${diff.toStringAsFixed(1)} points'),
                  Text(r.all == 0 ? '–' : '${(r.aiCases / r.all * 100).round()}%'),
                  Text(r.alertsPerCase == null ? '–' : r.alertsPerCase!.toStringAsFixed(1)),
                ];
              }(),
          ],
        ),
        const SizedBox(height: sp2),
        Text('"With AI" = the AI / CADe used field is Yes (set automatically after 30 s of AI use). This is an observational comparison, '
            'not a trial: case mix may differ, so judge differences with the confidence intervals and at least 100 cases in each column. '
            'Randomised trials of CADe mostly report absolute ADR gains of about 5–10 points; some real-world studies found little or no gain.',
            style: TextStyle(color: t.inkMuted, fontSize: 12)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    final s = app.s, qs = s.q;
    final base = app.store.procs.where((p) => p.type == type && (site.isEmpty || p.site == site)).toList();
    final inPeriod = base.where((p) => p.date.compareTo(from) >= 0 && p.date.compareTo(to) <= 0).toList();
    final volFrom = addMonths(to, -12);
    bool vol(Procedure p) => p.date.compareTo(volFrom) > 0 && p.date.compareTo(to) <= 0;
    final names = inPeriod.map((p) => p.endoscopist).toSet().toList()..sort();
    final sites = inPeriod.map((p) => p.site).toSet().toList()..sort();
    final groups = <(String, List<Procedure>, List<Procedure>)>[
      for (final n in endo.isEmpty ? names : [endo]) (n, inPeriod.where((p) => p.endoscopist == n).toList(), base.where((p) => p.endoscopist == n && vol(p)).toList()),
      if (sites.length > 1)
        for (final st in sites)
          (endo.isEmpty ? 'Centre: $st' : '$endo @ $st', inPeriod.where((p) => p.site == st && (endo.isEmpty || p.endoscopist == endo)).toList(),
              base.where((p) => p.site == st && (endo.isEmpty || p.endoscopist == endo) && vol(p)).toList()),
      if (endo.isEmpty) ('All endoscopists', inPeriod, base.where(vol).toList()),
    ];
    final results = [for (final g in groups) computeQI(type, g.$2, g.$3, qs)];
    final defs = qiDefs[type]!;
    final vladChoices = defs.where((q) => q.kind == QK.prop && !q.lower && s.target(type, q).$1 != null).toList();
    if (!vladChoices.any((q) => q.k == vladKey)) vladKey = vladChoices.isEmpty ? '' : vladChoices.first.k;

    Color cellBg(QStatus st) => switch (st) {
          QStatus.green => t.successTint,
          QStatus.amber || QStatus.watch => t.warningTint,
          QStatus.red => t.dangerTint,
          _ => Colors.transparent,
        };

    return ListView(padding: const EdgeInsets.all(sp6), children: [
      Panel(
        child: Wrap(spacing: sp3, runSpacing: sp3, crossAxisAlignment: WrapCrossAlignment.end, children: [
          LabeledField('Procedure', SelectIn(type, procTypes.entries.map((e) => (e.key, e.value.name)).toList(), (v) => setState(() => type = v)), width: 240),
          LabeledField('From', TextIn(from, (v) => setState(() => from = v), mono: true), width: 140),
          LabeledField('To', TextIn(to, (v) => setState(() => to = v), mono: true), width: 140),
          LabeledField('Centre', SelectIn(site, [('', 'All centres'), ...s.sites.map((x) => (x, x))], (v) => setState(() => site = v)), width: 180),
          LabeledField('Endoscopist', SelectIn(endo, [('', 'All'), ...{...names, if (endo.isNotEmpty) endo}.map((x) => (x, x))], (v) => setState(() => endo = v)), width: 180),
          OutlinedButton(onPressed: () => setState(() => from = addMonths(to, -24)), child: const Text('Rolling 24 months')),
          OutlinedButton(onPressed: () => _done(exportType(app.store, type, inPeriod)), child: const Text('Export CSV')),
          if (type == 'colon') OutlinedButton(onPressed: () => _done(exportQA(app.store)), child: const Text('Export for colonoscopy-qa')),
          OutlinedButton(onPressed: () => _done(exportAE(app.store)), child: const Text('Adverse-event register')),
        ]),
      ),
      Panel(
        title: '${procTypes[type]!.name}: ${inPeriod.length} procedures in period',
        child: inPeriod.isEmpty
            ? const EmptyNote('No procedures in this period.')
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: 1100, maxWidth: max(1100, 560 + groups.length * 150.0)),
                  child: SimpleTable(
                    headers: ['Indicator', 'Target', 'Source', ...groups.map((g) => g.$1)],
                    widths: {0: 280, 1: 150, 2: 170, for (var i = 0; i < groups.length; i++) 3 + i: 150},
                    numeric: {for (var i = 0; i < groups.length; i++) 3 + i},
                    rows: [
                      for (final q in defs)
                        [
                          Text(q.l),
                          Text(targetText(q, s.target(type, q))),
                          Text(q.src, style: TextStyle(fontSize: 12, color: t.inkMuted)),
                          for (final r in results)
                            Builder(builder: (context) {
                              final res = r[q.k]!;
                              final st = qStatus(q, res, s.target(type, q), qs);
                              return Tooltip(
                                message: statusLabel[st]!,
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(color: cellBg(st), borderRadius: BorderRadius.circular(6)),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                    Text(fmtQ(q, res.v), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                                    if (q.kind != QK.count)
                                      Text('n=${res.n is double ? (res.n as double).toInt() : res.n}${res.lo != null ? ' · ${fmtQ(q, res.lo)}–${fmtQ(q, res.hi)}' : ''}',
                                          style: TextStyle(fontSize: 11, color: t.inkMuted)),
                                    if (st == QStatus.low) Text('too few cases', style: TextStyle(fontSize: 11, color: t.inkMuted)),
                                  ]),
                                ),
                              );
                            }),
                        ],
                    ],
                  ),
                ),
              ),
      ),
      Text('Green: target met · Amber: minimum met, or above a "lower is better" target but not significantly · Red: below standard · '
          'Grey: fewer than ${qs.minN} cases (${qs.adrMinN} for ADR/APC/SSLDR). Brackets: 95% Wilson interval. Volume counts the 12 months before "To".',
          style: TextStyle(color: t.inkMuted, fontSize: 12)),
      if (type == 'colon' && inPeriod.isNotEmpty) ...[const SizedBox(height: sp5), _aiPanel(groups.where((g) => !g.$1.startsWith('Centre: ') && !g.$1.contains(' @ ')).toList())],
      const SizedBox(height: sp5),
      Wrap(spacing: sp5, runSpacing: sp5, children: [
        if (type == 'colon')
          SizedBox(width: 620, child: Panel(title: 'ADR funnel plot', child: SizedBox(height: 320, child: _Funnel(inPeriod, s.target('colon', defs.firstWhere((q) => q.k == 'adr')), qs)))),
        SizedBox(
          width: 620,
          child: Panel(
            title: 'Running performance (VLAD)',
            actions: [
              if (vladChoices.isNotEmpty)
                SizedBox(width: 300, child: SelectIn(vladKey, vladChoices.map((q) => (q.k, q.l)).toList(), (v) => setState(() => vladKey = v))),
            ],
            child: SizedBox(
              height: 320,
              child: vladChoices.isEmpty
                  ? const EmptyNote('No indicator with a target.')
                  : _Vlad(defs.firstWhere((q) => q.k == vladKey), endo.isEmpty ? inPeriod : inPeriod.where((p) => p.endoscopist == endo).toList(),
                      s.target(type, defs.firstWhere((q) => q.k == vladKey)).$1!.toDouble() / 100, qs),
            ),
          ),
        ),
      ]),
      Panel(title: 'Adverse events by AGREE grade and AIG economic grade', child: _aeMatrix(inPeriod)),
    ]);
  }

  void _done(String path) => toast(context, 'Saved $path');

  Widget _aeMatrix(List<Procedure> rows) {
    final aes = rows.expand((p) => p.aes).toList();
    if (aes.isEmpty) return const EmptyNote('No adverse events recorded in this period.');
    const econ = ['', 'α', 'β', 'γ', 'δ', 'ε'];
    final types = <String, int>{};
    for (final a in aes) {
      types[a.type] = (types[a.type] ?? 0) + 1;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SimpleTable(
        headers: ['AGREE grade', ...econ.map((e) => e.isEmpty ? 'no cost' : e), 'Total', 'Rate'],
        numeric: {1, 2, 3, 4, 5, 6, 7, 8},
        rows: [
          for (final g in agree.map((a) => a.$1))
            if (aes.any((a) => a.agree == g))
              [
                Text(g),
                for (final e in econ) Text('${aes.where((a) => a.agree == g && a.econ == e).length}'.replaceAll(RegExp(r'^0$'), '')),
                Text('${aes.where((a) => a.agree == g).length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${(aes.where((a) => a.agree == g).length / rows.length * 100).toStringAsFixed(2)}%'),
              ],
        ],
      ),
      const SizedBox(height: sp2),
      Text('By type: ${types.entries.map((e) => '${e.key} ${e.value}').join(' · ')}', style: TextStyle(color: context.tok.inkMuted, fontSize: 12)),
    ]);
  }
}

class _Funnel extends StatelessWidget {
  final List<Procedure> rows;
  final (num?, num?) target;
  final QSettings s;
  const _Funnel(this.rows, this.target, this.s);
  @override
  Widget build(BuildContext context) {
    final q = qiDefs['colon']!.firstWhere((q) => q.k == 'adr');
    final names = rows.map((p) => p.endoscopist).toSet();
    final pts = [
      for (final n in names)
        (n, computeOne(q, rows.where((p) => p.endoscopist == n).toList(), const [], s))
    ].where((e) => e.$2.n > 0).toList();
    final unit = computeOne(q, rows, const [], s);
    if (pts.isEmpty || unit.v == null) return const EmptyNote('No ADR-eligible procedures.');
    return CustomPaint(painter: _FunnelPainter(pts.map((e) => (e.$1, e.$2.n.toDouble(), e.$2.v!)).toList(), unit.v!, target.$1?.toDouble(), context.tok), size: Size.infinite);
  }
}

TextPainter _tp(String s, Color c, [double size = 11]) =>
    TextPainter(text: TextSpan(text: s, style: TextStyle(color: c, fontSize: size)), textDirection: TextDirection.ltr)..layout();

class _FunnelPainter extends CustomPainter {
  final List<(String, double, double)> pts;
  final double p0;
  final double? target;
  final Tok t;
  _FunnelPainter(this.pts, this.p0, this.target, this.t);
  @override
  void paint(Canvas c, Size sz) {
    const l = 44.0, r = 12.0, top = 8.0, b = 34.0;
    final maxN = max(pts.map((p) => p.$2).reduce(max), 40) * 1.1;
    final vals = [...pts.map((p) => p.$3), p0, if (target != null) target! / 100];
    final ymin = max(0.0, vals.reduce(min) - .08), ymax = min(1.0, vals.reduce(max) + .08);
    double x(double n) => l + n / maxN * (sz.width - l - r);
    double y(double v) => top + (1 - (v - ymin) / (ymax - ymin)) * (sz.height - top - b);
    final grid = Paint()..color = t.border;
    for (var i = 0; i <= 5; i++) {
      final v = ymin + (ymax - ymin) * i / 5;
      c.drawLine(Offset(l, y(v)), Offset(sz.width - r, y(v)), grid);
      final tp = _tp('${(v * 100).toStringAsFixed(0)}%', t.inkMuted);
      tp.paint(c, Offset(l - tp.width - 4, y(v) - 7));
      final n = maxN * i / 5;
      final tn = _tp('${n.round()}', t.inkMuted);
      tn.paint(c, Offset(x(n) - tn.width / 2, sz.height - b + 4));
    }
    for (final (z, col) in [(1.96, t.warning), (3.09, t.dangerSolid)]) {
      for (final side in [0, 1]) {
        final path = Path();
        for (var k = 1; k <= 60; k++) {
          final n = max(4.0, maxN * k / 60);
          final lim = funnelLimits(p0, n, z);
          final v = (side == 0 ? lim.$1 : lim.$2).clamp(ymin, ymax);
          k == 1 ? path.moveTo(x(n), y(v)) : path.lineTo(x(n), y(v));
        }
        c.drawPath(path, Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
      }
    }
    c.drawLine(Offset(l, y(p0)), Offset(sz.width - r, y(p0)), Paint()
      ..color = t.primary
      ..strokeWidth = 2);
    if (target != null) {
      c.drawLine(Offset(l, y(target! / 100)), Offset(sz.width - r, y(target! / 100)), Paint()
        ..color = t.success
        ..strokeWidth = 1.5);
      _tp('target ${target!.toStringAsFixed(0)}%', t.success).paint(c, Offset(sz.width - r - 70, y(target! / 100) - 15));
    }
    for (final (name, n, v) in pts) {
      final lim = funnelLimits(p0, n, 3.09);
      final col = v < lim.$1 ? t.dangerSolid : v > lim.$2 ? t.success : t.primary;
      c.drawCircle(Offset(x(n), y(v)), 6, Paint()..color = col);
      _tp('$name ${(v * 100).toStringAsFixed(1)}%', t.ink).paint(c, Offset(x(n) + 9, y(v) - 7));
    }
    final cap = _tp('ADR-eligible procedures · line = unit ADR · curves = 95% and 99.8% limits', t.inkMuted);
    cap.paint(c, Offset((sz.width - cap.width) / 2, sz.height - 15));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

class _Vlad extends StatelessWidget {
  final QI q;
  final List<Procedure> rows;
  final double p0;
  final QSettings s;
  const _Vlad(this.q, this.rows, this.p0, this.s);
  @override
  Widget build(BuildContext context) {
    final ys = vlad(q, rows, p0, s);
    if (ys.length < 3) return const EmptyNote('Not enough eligible cases.');
    return CustomPaint(painter: _VladPainter(ys, p0, context.tok), size: Size.infinite);
  }
}

class _VladPainter extends CustomPainter {
  final List<double> ys;
  final double p0;
  final Tok t;
  _VladPainter(this.ys, this.p0, this.t);
  @override
  void paint(Canvas c, Size sz) {
    const l = 40.0, r = 12.0, top = 8.0, b = 30.0;
    final ymin = min(0.0, ys.reduce(min)) - 1, ymax = max(0.0, ys.reduce(max)) + 1;
    double x(int i) => l + i / (ys.length - 1) * (sz.width - l - r);
    double y(double v) => top + (1 - (v - ymin) / (ymax - ymin)) * (sz.height - top - b);
    c.drawLine(Offset(l, y(0)), Offset(sz.width - r, y(0)), Paint()..color = t.borderStrong);
    for (var i = 0; i <= 4; i++) {
      final v = ymin + (ymax - ymin) * i / 4;
      final tp = _tp('${v.round()}', t.inkMuted);
      tp.paint(c, Offset(l - tp.width - 4, y(v) - 7));
    }
    final path = Path()..moveTo(x(0), y(ys[0]));
    for (var i = 1; i < ys.length; i++) {
      path.lineTo(x(i), y(ys[i]));
    }
    c.drawPath(path, Paint()
      ..color = ys.last >= 0 ? t.success : t.dangerSolid
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
    final cap = _tp('Case number (${ys.length - 1} eligible) · target ${(p0 * 100).toStringAsFixed(0)}% · '
        'final ${ys.last >= 0 ? '+' : ''}${ys.last.toStringAsFixed(1)} (above 0 = better than target)', t.inkMuted);
    cap.paint(c, Offset((sz.width - cap.width) / 2, sz.height - 15));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}
