import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../models.dart';
import '../report_pdf.dart';
import '../schema.dart';
import '../theme.dart';
import '../widgets.dart';

class WorklistScreen extends StatefulWidget {
  final AppState app;
  const WorklistScreen(this.app, {super.key});
  @override
  State<WorklistScreen> createState() => _WorklistScreenState();
}

class _WorklistScreenState extends State<WorklistScreen> {
  String type = '', site = '', status = '', q = '';

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final t = context.tok;
    var rows = app.store.procs.toList()..sort((a, b) => (b.date + b.time).compareTo(a.date + a.time));
    rows = rows
        .where((p) =>
            (type.isEmpty || p.type == type) &&
            (site.isEmpty || p.site == site) &&
            (status.isEmpty || p.status == status) &&
            (q.isEmpty || '${p.uhid} ${p.name} ${p.endoscopist}'.toLowerCase().contains(q.toLowerCase())))
        .toList();
    final shown = rows.take(300).toList();
    return ListView(padding: const EdgeInsets.all(sp6), children: [
      if (app.orders.isNotEmpty)
        Panel(
          title: 'Orders from OPERAI Clinic (${app.orders.length})',
          actions: [TextButton.icon(onPressed: () => setState(app.refreshOrders), icon: const Icon(Icons.refresh, size: 18), label: const Text('Refresh'))],
          child: SimpleTable(
            headers: const ['Date', 'Procedure', 'UHID', 'Patient', 'Age/Sex', 'Referred by', 'Notes', ''],
            widths: const {0: 110, 1: 90, 2: 140, 7: 200},
            rows: [
              for (final o in app.orders)
                [
                  Text(o.date), TypeTag(o.type, procTypes[o.type]!.short),
                  Text(o.uhid, style: const TextStyle(fontFamily: monoFont, fontSize: 13)), Text(o.name),
                  Text('${o.age ?? ''} ${o.sex}'), Text(o.referrer), Text(o.notes, overflow: TextOverflow.ellipsis),
                  FilledButton(onPressed: () => app.open(app.startFromOrder(o), Screen.capture), child: const Text('Start procedure')),
                ],
            ],
          ),
        ),
      Panel(
        title: 'Procedures',
        actions: [
          FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, controlLg)),
              onPressed: () => newProcedureDialog(context, app),
              icon: const Icon(Icons.add),
              label: const Text('New procedure')),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: sp3, runSpacing: sp3, crossAxisAlignment: WrapCrossAlignment.end, children: [
            LabeledField('Type', SelectIn(type, [('', 'All types'), ...procTypes.entries.map((e) => (e.key, e.value.short))], (v) => setState(() => type = v)), width: 160),
            LabeledField('Centre', SelectIn(site, [('', 'All centres'), ...app.s.sites.map((s) => (s, s))], (v) => setState(() => site = v)), width: 180),
            LabeledField('Status', SelectIn(status, const [('', 'Any'), ('draft', 'Draft'), ('final', 'Final')], (v) => setState(() => status = v)), width: 140),
            LabeledField('Search UHID, name, endoscopist', TextIn(q, (v) => setState(() => q = v)), width: 300),
          ]),
          const SizedBox(height: sp4),
          if (rows.isEmpty)
            const EmptyNote('No procedures yet. Click "New procedure", start one from an OPERAI Clinic order, or load demo data in Settings.')
          else
            SimpleTable(
              headers: const ['Date', 'Type', 'UHID / patient', 'Age/Sex', 'Endoscopist', 'Centre', 'Indication', 'Status', 'Adverse events', ''],
              widths: const {0: 130, 1: 70, 3: 80, 7: 90, 9: 290},
              rows: [
                for (final p in shown)
                  [
                    Text('${p.date} ${p.time}'),
                    TypeTag(p.type, procTypes[p.type]!.short),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.uhid, style: const TextStyle(fontFamily: monoFont, fontSize: 13)),
                      if (p.name.isNotEmpty) Text(p.name, style: TextStyle(fontSize: 12, color: t.inkMuted)),
                    ]),
                    Text('${p.age ?? ''} ${p.sex}'),
                    Text(p.endoscopist),
                    Text(p.site),
                    Text(fieldOf(p.type, 'indication')!.display(p.f['indication']), overflow: TextOverflow.ellipsis),
                    Badge2(p.isFinal ? 'Final' : 'Draft', kind: p.isFinal ? BadgeKind.success : BadgeKind.warning),
                    p.aes.isEmpty ? const Text('') : Badge2(p.aes.map((a) => a.label).join(', '), kind: BadgeKind.danger),
                    Wrap(spacing: 4, children: [
                      TextButton(onPressed: () => app.open(p, Screen.capture), child: const Text('Capture')),
                      TextButton(onPressed: () => app.open(p, Screen.report), child: const Text('Report')),
                      IconButton(
                          tooltip: 'Open PDF',
                          onPressed: () async => openWithSystem(await saveReportPdf(app.store, p)),
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 20)),
                      IconButton(
                          tooltip: 'Delete',
                          onPressed: () async {
                            if (await confirmDialog(context, 'Delete this procedure, its images and its record? Videos stay in the videos folder.', ok: 'Delete')) {
                              app.store.delete(p);
                              if (app.cur?.id == p.id) app.open(null);
                              setState(() {});
                            }
                          },
                          icon: Icon(Icons.delete_outline, size: 20, color: t.dangerSolid)),
                    ]),
                  ],
              ],
            ),
          if (rows.length > shown.length) EmptyNote('Showing ${shown.length} of ${rows.length}; use the filters.'),
        ]),
      ),
    ]);
  }
}

Future<void> newProcedureDialog(BuildContext context, AppState app) async {
  final s = app.s;
  final p = Procedure(
    type: app.cur?.type ?? 'colon',
    site: app.cur?.site ?? (s.sites.isNotEmpty ? s.sites.first : ''),
    endoscopist: app.cur?.endoscopist ?? (s.endoscopists.isNotEmpty ? s.endoscopists.first : ''),
  );
  final go = await showDialog<Screen>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setD) {
      final ok = p.uhid.trim().isNotEmpty;
      return AlertDialog(
        title: const Text('New procedure'),
        content: SizedBox(
          width: 760,
          child: Wrap(spacing: sp3, runSpacing: sp3, children: [
            LabeledField('Procedure', SelectIn(p.type, procTypes.entries.map((e) => (e.key, e.value.name)).toList(), (v) => setD(() => p.type = v)), required: true),
            LabeledField('UHID / hospital no.', TextIn(p.uhid, (v) => setD(() => p.uhid = v.trim()), mono: true), required: true),
            LabeledField('Patient name', TextIn(p.name, (v) => p.name = v)),
            LabeledField('Age', TextIn('', (v) => p.age = num.tryParse(v), numeric: true), required: true, width: 110),
            LabeledField('Sex', SelectIn(p.sex, const [('', '—'), ('M', 'Male'), ('F', 'Female')], (v) => p.sex = v), width: 120),
            LabeledField('Phone', TextIn(p.phone, (v) => p.phone = v)),
            LabeledField('Referring doctor', TextIn(p.referrer, (v) => p.referrer = v)),
            LabeledField('Centre', SelectIn(p.site, s.sites.map((x) => (x, x)).toList(), (v) => p.site = v)),
            LabeledField('Endoscopist', TextIn(p.endoscopist, (v) => p.endoscopist = v.trim()), required: true),
            LabeledField('Assistant / nurse', TextIn(p.assistant, (v) => p.assistant = v)),
            LabeledField('Date', TextIn(p.date, (v) => p.date = v, mono: true), width: 140),
            LabeledField('Time', TextIn(p.time, (v) => p.time = v, mono: true), width: 100),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          OutlinedButton(onPressed: ok ? () => Navigator.pop(c, Screen.report) : null, child: const Text('Create and open report')),
          FilledButton(onPressed: ok ? () => Navigator.pop(c, Screen.capture) : null, child: const Text('Create and start capture')),
        ],
      );
    }),
  );
  if (go != null) app.open(app.create(p), go);
}
