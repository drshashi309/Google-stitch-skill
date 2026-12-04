import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import '../app_state.dart';
import '../models.dart';
import '../operai_link.dart';
import '../report_pdf.dart';
import '../schema.dart';
import '../theme.dart';
import '../widgets.dart';
import 'gallery.dart';

class ReportScreen extends StatefulWidget {
  final AppState app;
  const ReportScreen(this.app, {super.key});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  Set<String> missing = {};
  bool addingAE = false;
  late AdverseEvent draftAE = AdverseEvent(type: aeTypes.first, agree: 'I');

  AppState get app => widget.app;

  void _set(Procedure p, String k, dynamic v, {bool top = false}) {
    if (top) {
      switch (k) {
        case 'uhid': p.uhid = v;
        case 'name': p.name = v;
        case 'age': p.age = num.tryParse('$v');
        case 'sex': p.sex = v;
        case 'phone': p.phone = v;
        case 'referrer': p.referrer = v;
        case 'date': p.date = v;
        case 'time': p.time = v;
        case 'site': p.site = v;
        case 'endoscopist': p.endoscopist = v;
        case 'assistant': p.assistant = v;
      }
    } else {
      p.f[k] = v;
    }
    if (p.isFinal) p.status = 'draft'; // any edit re-opens the report
    missing.remove(k);
    app.changed(p);
  }

  Widget _field(Procedure p, Field fd) {
    final v = p.f[fd.k];
    final miss = missing.contains(fd.k);
    final key = ValueKey('${p.id}.${fd.k}');
    Widget input;
    switch (fd.t) {
      case FT.sel:
        input = SelectIn(v == null ? '' : '$v', fd.o, (x) => setState(() => _set(p, fd.k, x)), key: key);
      case FT.num:
        input = TextIn(v == null ? '' : fd.display(v), (x) => _set(p, fd.k, x.isEmpty ? null : (num.tryParse(x) ?? x)), numeric: true, key: ValueKey('$key${fd.auto ? v : ''}'));
      case FT.ta:
        input = TextIn(v == null ? '' : '$v', (x) => _set(p, fd.k, x), multiline: true, key: key);
      default:
        input = TextIn(v == null ? '' : '$v', (x) => _set(p, fd.k, x), key: key);
    }
    return LabeledField(fd.l, input, required: fd.req, auto: fd.auto, missing: miss, width: fd.t == FT.ta ? 760 : 240);
  }

  Widget _top(Procedure p, String k, String l, String v, {bool req = false, bool mono = false, double w = 240, List<(String, String)>? opts}) =>
      LabeledField(
        l,
        opts != null
            ? SelectIn(v, opts, (x) => setState(() => _set(p, k, x, top: true)), key: ValueKey('${p.id}.$k'))
            : TextIn(v, (x) => _set(p, k, x, top: true), mono: mono, key: ValueKey('${p.id}.$k')),
        required: req,
        missing: missing.contains(k),
        width: w,
      );

  Future<void> _finalise(Procedure p) async {
    final miss = app.missing(p);
    setState(() => missing = miss.map((f) => f.k).toSet());
    if (miss.isNotEmpty &&
        !await confirmDialog(context, '${miss.length} quality field(s) are empty:\n\n${miss.map((f) => '• ${f.l}').join('\n')}\n\nThese feed the quality indicators. Finalise anyway?',
            ok: 'Finalise anyway')) {
      return;
    }
    final msg = await app.finalise(p);
    if (mounted) toast(context, msg);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = app.cur;
    final t = context.tok;
    if (p == null) {
      return const Center(child: EmptyNote('No procedure open. Open one from the Worklist or create a new one.'));
    }
    Widget grid(List<Field> fs) => Wrap(spacing: sp4, runSpacing: sp4, children: [for (final f in fs.where((f) => f.visible(p))) _field(p, f)]);
    return ListView(padding: const EdgeInsets.all(sp6), children: [
      Row(children: [
        TypeTag(p.type, procTypes[p.type]!.short),
        const SizedBox(width: sp2),
        Expanded(child: Text('${procTypes[p.type]!.name} — ${p.uhid} ${p.name}', style: Theme.of(context).textTheme.titleLarge)),
        Badge2(p.isFinal ? 'Final' : 'Draft', kind: p.isFinal ? BadgeKind.success : BadgeKind.warning),
        if (p.exportedAt.isNotEmpty) ...[const SizedBox(width: sp2), const Badge2('Sent to OPERAI Clinic', kind: BadgeKind.primary)],
        const SizedBox(width: sp3),
        OutlinedButton.icon(
          onPressed: () async {
            final bytes = await buildReportPdf(app.store, p);
            await Printing.layoutPdf(onLayout: (_) async => bytes, name: '${p.uhid}_${p.date}');
          },
          icon: const Icon(Icons.print_outlined),
          label: const Text('Print'),
        ),
        const SizedBox(width: sp2),
        OutlinedButton.icon(onPressed: () async => openWithSystem(await saveReportPdf(app.store, p)), icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('Open PDF')),
        const SizedBox(width: sp2),
        OutlinedButton.icon(
          onPressed: () async {
            final pdf = await saveReportPdf(app.store, p);
            final dir = sendToClinic(app.store, p, pdf);
            app.changed(p);
            if (context.mounted) toast(context, 'Sent to OPERAI Clinic: $dir');
          },
          icon: const Icon(Icons.send_outlined),
          label: const Text('Send to OPERAI Clinic'),
        ),
        const SizedBox(width: sp2),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, controlLg)),
          onPressed: () => _finalise(p),
          icon: const Icon(Icons.check),
          label: const Text('Finalise report'),
        ),
      ]),
      const SizedBox(height: sp5),
      if (missing.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(bottom: sp5),
          padding: const EdgeInsets.all(sp3),
          decoration: BoxDecoration(color: t.warningTint, borderRadius: BorderRadius.circular(8)),
          child: Text('Quality fields missing (marked in red). They feed the quality indicators.', style: TextStyle(color: t.warning, fontWeight: FontWeight.w600)),
        ),
      Panel(
        title: 'Patient and procedure',
        child: Wrap(spacing: sp4, runSpacing: sp4, children: [
          _top(p, 'uhid', 'UHID / hospital no.', p.uhid, req: true, mono: true),
          _top(p, 'name', 'Patient name', p.name),
          _top(p, 'age', 'Age', p.age == null ? '' : '${p.age}', req: true, w: 110),
          _top(p, 'sex', 'Sex', p.sex, w: 120, opts: const [('', '—'), ('M', 'Male'), ('F', 'Female')]),
          _top(p, 'phone', 'Phone', p.phone),
          _top(p, 'referrer', 'Referring doctor', p.referrer),
          _top(p, 'date', 'Date', p.date, req: true, mono: true, w: 140),
          _top(p, 'time', 'Time', p.time, mono: true, w: 100),
          _top(p, 'site', 'Centre', p.site, opts: app.s.sites.map((x) => (x, x)).toList()),
          _top(p, 'endoscopist', 'Endoscopist', p.endoscopist, req: true),
          _top(p, 'assistant', 'Assistant / nurse', p.assistant),
        ]),
      ),
      Panel(title: 'Pre-procedure', child: grid(commonFields)),
      Panel(title: '${procTypes[p.type]!.name} details', child: grid(procFields[p.type]!)),
      Panel(title: 'Findings and plan', child: grid(outcomeFields)),
      Panel(title: 'Images — ticked images go in the report', child: Gallery(app)),
      Panel(
        title: 'Adverse events (AGREE + AIG economic grade)',
        actions: [if (!addingAE) OutlinedButton.icon(onPressed: () => setState(() => addingAE = true), icon: const Icon(Icons.add), label: const Text('Add adverse event'))],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (p.aes.isEmpty && !addingAE) const EmptyNote('No adverse events recorded.'),
          if (p.aes.isNotEmpty)
            SimpleTable(
              headers: const ['Type', 'Timing', 'Date', 'ASGE', 'AIG-AGREE', 'Cost', 'Days / ICU', 'Management', ''],
              widths: const {4: 100, 8: 50},
              rows: [
                for (final a in p.aes)
                  [
                    Text(a.type), Text(aeTiming.firstWhere((x) => x.$1 == a.timing, orElse: () => (a.timing, a.timing)).$2), Text(a.date), Text(a.asge),
                    Badge2(a.label, kind: BadgeKind.danger), Text(a.cost == null ? '' : '${app.s.currency}${a.cost}'), Text('${a.days} / ${a.icu}'), Text(a.notes),
                    IconButton(
                        icon: Icon(Icons.delete_outline, color: t.dangerSolid, size: 18),
                        onPressed: () async {
                          if (await confirmDialog(context, 'Remove this adverse event?', ok: 'Remove')) {
                            p.aes.remove(a);
                            app.changed(p);
                          }
                        }),
                  ],
              ],
            ),
          if (addingAE) ...[
            const SizedBox(height: sp3),
            Wrap(spacing: sp4, runSpacing: sp4, children: [
              LabeledField('Event type', SelectIn(draftAE.type, aeTypes.map((x) => (x, x)).toList(), (v) => draftAE.type = v)),
              LabeledField('Timing', SelectIn(draftAE.timing, aeTiming, (v) => draftAE.timing = v)),
              LabeledField('Date detected', TextIn(draftAE.date, (v) => draftAE.date = v, mono: true), width: 140),
              LabeledField('ASGE severity', SelectIn(draftAE.asge, asgeSeverity, (v) => draftAE.asge = v)),
              LabeledField('AGREE grade', SelectIn(draftAE.agree, agree, (v) => draftAE.agree = v), width: 520),
              LabeledField('Extra cost to patient (${app.s.currency})', TextIn('', (v) => draftAE.cost = num.tryParse(v), numeric: true)),
              LabeledField('Extra hospital days', TextIn('', (v) => draftAE.days = int.tryParse(v) ?? 0, numeric: true), width: 150),
              LabeledField('ICU days', TextIn('', (v) => draftAE.icu = int.tryParse(v) ?? 0, numeric: true), width: 120),
              LabeledField('Management / outcome', TextIn('', (v) => draftAE.notes = v, multiline: true), width: 760),
            ]),
            const SizedBox(height: sp3),
            Row(children: [
              FilledButton(
                onPressed: () {
                  draftAE.econ = aigSuffix(draftAE.cost, app.s.baselineCost);
                  p.aes.add(draftAE);
                  app.changed(p);
                  toast(context, 'Adverse event recorded: AGREE ${draftAE.label}');
                  setState(() {
                    addingAE = false;
                    draftAE = AdverseEvent(type: aeTypes.first, agree: 'I');
                  });
                },
                child: const Text('Save adverse event'),
              ),
              const SizedBox(width: sp2),
              TextButton(onPressed: () => setState(() => addingAE = false), child: const Text('Cancel')),
              const SizedBox(width: sp3),
              Expanded(
                child: Text('Economic grade: α ≈1×, β 2–5×, γ 6–20×, δ 21–50×, ε >50× the baseline procedure cost (${app.s.currency}${app.s.baselineCost}).',
                    style: TextStyle(color: t.inkMuted, fontSize: 12)),
              ),
            ]),
          ],
        ]),
      ),
      Panel(
        title: 'Follow-up (AIG audit model)',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('24-hour review: ${p.fu24.done ? '${p.fu24.status} on ${p.fu24.date} ${p.fu24.notes}' : 'not yet done'}'),
          Text('30-day call (due ${addDays(p.date, 30)}): ${p.fu30.done ? '${p.fu30.status} on ${p.fu30.date} ${p.fu30.notes}' : 'not yet done'}'),
          const SizedBox(height: sp2),
          Wrap(spacing: sp2, children: [
            OutlinedButton(onPressed: () => setState(() { p.fu24 = FollowUp(status: 'ok', date: today()); app.changed(p); }), child: const Text('24 h: no problems')),
            OutlinedButton(onPressed: () => setState(() { recordFu30(p, 'ok'); app.changed(p); }), child: const Text('30 days: no problems')),
            OutlinedButton(onPressed: () => setState(() { recordFu30(p, 'unreachable'); app.changed(p); }), child: const Text('30 days: unreachable')),
          ]),
          if (p.videos.isNotEmpty) ...[
            const SizedBox(height: sp3),
            Text('Videos', style: Theme.of(context).textTheme.labelMedium),
            for (final v in p.videos)
              TextButton.icon(
                onPressed: () => openWithSystem(app.store.abs(v.file)),
                icon: const Icon(Icons.movie_outlined, size: 18),
                label: Text('${v.file}  (${v.secs} s, ${(v.bytes / 1e6).toStringAsFixed(1)} MB)'),
              ),
          ],
          if (p.orderId.isNotEmpty) Text('OPERAI Clinic order: ${p.orderId}', style: TextStyle(color: t.inkMuted, fontSize: 12)),
        ]),
      ),
      Text('ID ${p.id}', style: TextStyle(color: t.inkMuted, fontSize: 12, fontFamily: monoFont)),
    ]);
  }
}

void recordFu30(Procedure p, String status, [String notes = '']) {
  p.fu30 = FollowUp(status: status, date: today(), notes: notes);
  if (status == 'ok' && (p.type == 'ercp' || p.type == 'eus')) {
    if (fs(p, 'fu_hospital_visit').isEmpty) p.f['fu_hospital_visit'] = 'no';
    if (p.type == 'ercp' && fs(p, 'fu_biliary_intervention').isEmpty) p.f['fu_biliary_intervention'] = 'no';
  }
}
