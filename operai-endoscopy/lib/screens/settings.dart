import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../exports.dart';
import '../schema.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'capture.dart' show resolutions;

class SettingsScreen extends StatefulWidget {
  final AppState app;
  const SettingsScreen(this.app, {super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String tType = 'colon';
  AppState get app => widget.app;
  AppSettings get s => app.s;

  void save([String? msg]) {
    app.store.saveSettings();
    app.changed();
    if (msg != null) toast(context, msg);
  }

  Future<void> _pickKey(void Function(String) set) async {
    final k = await showDialog<String>(
      context: context,
      builder: (c) => KeyboardListener(
        focusNode: FocusNode()..requestFocus(),
        autofocus: true,
        onKeyEvent: (e) {
          if (e is KeyDownEvent) Navigator.pop(c, e.logicalKey.keyLabel);
        },
        child: const AlertDialog(content: Text('Press the key or the foot pedal now…')),
      ),
    );
    if (k != null && k.isNotEmpty) {
      set(k);
      save('Key set to $k');
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    final qs = qiDefs[tType]!.where((q) => q.kind != QK.count || q.k == 'volume').toList();
    return ListView(padding: const EdgeInsets.all(sp6), children: [
      Panel(
        title: 'Hospital and report header',
        child: Wrap(spacing: sp4, runSpacing: sp4, crossAxisAlignment: WrapCrossAlignment.end, children: [
          LabeledField('Hospital / unit name', TextIn(s.hospital, (v) => s.hospital = v), width: 360),
          LabeledField('Address', TextIn(s.address, (v) => s.address = v), width: 420),
          LabeledField('Phone', TextIn(s.phone, (v) => s.phone = v)),
          LabeledField('Centres (comma-separated)', TextIn(s.sites.join(', '), (v) => s.sites = v.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList()), width: 420),
          LabeledField('Endoscopists (comma-separated)', TextIn(s.endoscopists.join(', '), (v) => s.endoscopists = v.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList()), width: 420),
          OutlinedButton.icon(
            onPressed: () async {
              final r = await FilePicker.pickFile(type: FileType.image);
              if (r?.path != null) {
                s.logoFile = r!.path!;
                save('Logo set');
                setState(() {});
              }
            },
            icon: const Icon(Icons.image_outlined),
            label: Text(s.logoFile.isEmpty ? 'Choose logo' : 'Logo: ${s.logoFile.split(RegExp(r'[\\/]')).last}'),
          ),
          FilledButton(onPressed: () => save('Settings saved'), child: const Text('Save')),
        ]),
      ),
      Panel(
        title: 'Capture',
        child: Wrap(spacing: sp4, runSpacing: sp4, crossAxisAlignment: WrapCrossAlignment.end, children: [
          LabeledField('Default resolution', SelectIn(s.resolution, resolutions, (v) => setState(() { s.resolution = v; save(); }))),
          LabeledField('Frame rate', SelectIn('${s.fps}', const [('25', '25 fps'), ('30', '30 fps'), ('50', '50 fps'), ('60', '60 fps')], (v) => setState(() { s.fps = int.parse(v); save(); })), width: 140),
          LabeledField('Video bitrate (Mbps)', SelectIn('${s.videoMbps}', const [('6', '6 – 720p'), ('12', '12 – 1080p'), ('20', '20 – 1080p60'), ('40', '40 – 4K'), ('60', '60 – 4K high')], (v) => setState(() { s.videoMbps = int.parse(v); save(); })), width: 180),
          LabeledField('Images in report', SelectIn('${s.reportImages}', const [('4', '4'), ('6', '6'), ('8', '8'), ('9', '9'), ('12', '12')], (v) => setState(() { s.reportImages = int.parse(v); save(); })), width: 140),
          OutlinedButton(onPressed: () => _pickKey((k) => s.captureKey = k), child: Text('Capture key: ${s.captureKey}  (change)')),
          OutlinedButton(onPressed: () => _pickKey((k) => s.recordKey = k), child: Text('Record key: ${s.recordKey}  (change)')),
        ]),
      ),
      Panel(
        title: 'AI polyp detection (CADe)',
        child: ListenableBuilder(
          listenable: app.ai,
          builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(sp3),
              decoration: BoxDecoration(color: t.warningTint, borderRadius: BorderRadius.circular(8)),
              child: Text('Research and audit aid only. This is NOT a cleared medical device (CDSCO/CE/FDA). The endoscopist must judge every '
                  'finding; a missing box never means "no polyp". Train and validate a model with the ai-training kit in EndoQI Capture.',
                  style: TextStyle(color: t.ink, fontSize: 13)),
            ),
            const SizedBox(height: sp3),
            Wrap(spacing: sp4, runSpacing: sp4, crossAxisAlignment: WrapCrossAlignment.end, children: [
              OutlinedButton.icon(
                onPressed: app.ai.loading
                    ? null
                    : () async {
                        final r = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['onnx']);
                        if (r?.path == null) return;
                        final ok = await app.ai.installModel(r!.path!);
                        if (context.mounted) toast(context, ok ? 'AI model loaded and tested' : app.ai.error);
                        setState(() {});
                      },
                icon: const Icon(Icons.memory_outlined),
                label: Text(s.aiModel.isEmpty ? 'Load model (.onnx)…' : 'Model: ${s.aiModel.split(RegExp(r'[\\/]')).last}  (change)'),
              ),
              if (s.aiModel.isNotEmpty)
                TextButton(
                    onPressed: () async {
                      await app.ai.setEnabled(false);
                      app.ai.engine.close();
                      s.aiModel = '';
                      save('AI model removed');
                      setState(() {});
                    },
                    child: const Text('Remove model')),
              LabeledField('Sensitivity: confidence threshold', TextIn(s.aiConf.toStringAsFixed(2), (v) => s.aiConf = (double.tryParse(v) ?? s.aiConf).clamp(0.05, 0.95), numeric: true), width: 230),
              LabeledField('Frames before a box shows', SelectIn('${s.aiMinHits}', const [('1', '1 – fastest'), ('2', '2 – recommended'), ('3', '3'), ('4', '4 – fewest false alarms')], (v) => setState(() { s.aiMinHits = int.parse(v); save(); })), width: 220),
              LabeledField('AI frames per second (max)', SelectIn('${s.aiMaxFps}', const [('5', '5'), ('10', '10'), ('15', '15'), ('20', '20')], (v) => setState(() { s.aiMaxFps = int.parse(v); save(); })), width: 200),
              LabeledField('Model input size (if unknown)', SelectIn('${s.aiImgsz}', const [('320', '320'), ('416', '416'), ('512', '512'), ('640', '640'), ('800', '800')], (v) => setState(() { s.aiImgsz = int.parse(v); save(); })), width: 200),
              OutlinedButton(onPressed: () => _pickKey((k) => s.aiKey = k), child: Text('AI on/off key: ${s.aiKey}  (change)')),
              FilledButton(onPressed: () => save('Settings saved'), child: const Text('Save')),
            ]),
            const SizedBox(height: sp2),
            Wrap(spacing: sp5, children: [
              for (final (label, get, set) in [
                ('Soft beep on each new detection', () => s.aiBeep, (bool v) => s.aiBeep = v),
                ('Save a still (tag "Polyp") on each new detection', () => s.aiSnapshot, (bool v) => s.aiSnapshot = v),
                ('Show confidence % on the box', () => s.aiShowConf, (bool v) => s.aiShowConf = v),
              ])
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Checkbox(value: get(), onChanged: (v) => setState(() { set(v ?? false); save(); })),
                  Text(label, style: TextStyle(color: t.ink, fontSize: 13)),
                ]),
            ]),
            if (app.ai.statusLine().isNotEmpty)
              Text(app.ai.statusLine(), style: TextStyle(color: app.ai.error.isNotEmpty ? t.danger : t.inkMuted, fontSize: 12)),
          ]),
        ),
      ),
      Panel(
        title: 'Quality monitoring',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: sp4, runSpacing: sp4, crossAxisAlignment: WrapCrossAlignment.end, children: [
            LabeledField('ADR minimum age', TextIn('${s.adrMinAge}', (v) => s.adrMinAge = int.tryParse(v) ?? s.adrMinAge, numeric: true), width: 150),
            LabeledField('ADR includes', SelectIn(s.adrScope, const [('all', 'Screening, FIT+, surveillance and diagnostic'), ('screening', 'Screening and FIT+ only')], (v) => s.adrScope = v), width: 340),
            LabeledField('Minimum cases to judge a rate', TextIn('${s.minN}', (v) => s.minN = int.tryParse(v) ?? s.minN, numeric: true), width: 220),
            LabeledField('Minimum cases for ADR', TextIn('${s.adrMinN}', (v) => s.adrMinN = int.tryParse(v) ?? s.adrMinN, numeric: true), width: 180),
            LabeledField('AIG baseline procedure cost', TextIn('${s.baselineCost}', (v) => s.baselineCost = num.tryParse(v) ?? s.baselineCost, numeric: true), width: 200),
            LabeledField('Currency', TextIn(s.currency, (v) => s.currency = v), width: 100),
            FilledButton(onPressed: () => save('Settings saved'), child: const Text('Save')),
          ]),
          const SizedBox(height: sp5),
          Row(children: [
            Text('Targets for ', style: Theme.of(context).textTheme.titleMedium),
            SizedBox(width: 260, child: SelectIn(tType, procTypes.entries.map((e) => (e.key, e.value.name)).toList(), (v) => setState(() => tType = v))),
            const Spacer(),
            TextButton(
                onPressed: () {
                  s.targets.remove(tType);
                  save('Targets reset to the published defaults');
                  setState(() {});
                },
                child: const Text('Reset to published defaults')),
          ]),
          const SizedBox(height: sp3),
          SimpleTable(
            key: ValueKey('targets$tType${s.targets[tType]?.length}'),
            headers: const ['Indicator', 'Source', 'Minimum', 'Aspirational', 'Direction'],
            widths: const {2: 140, 3: 140, 4: 140},
            rows: [
              for (final q in qs)
                [
                  Text(q.l),
                  Text(q.src, style: TextStyle(fontSize: 12, color: t.inkMuted)),
                  for (final i in [0, 1])
                    TextIn('${(i == 0 ? s.target(tType, q).$1 : s.target(tType, q).$2) ?? ''}', (v) {
                      final cur = s.target(tType, q);
                      final nv = v.trim().isEmpty ? null : num.tryParse(v);
                      s.targets.putIfAbsent(tType, () => {})[q.k] = i == 0 ? [nv, cur.$2] : [cur.$1, nv];
                      app.store.saveSettings();
                    }, numeric: true),
                  Text(q.lower ? 'lower is better' : 'higher is better', style: TextStyle(fontSize: 12, color: t.inkMuted)),
                ],
            ],
          ),
        ]),
      ),
      Panel(
        title: 'OPERAI Clinic link',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('OPERAI Clinic drops procedure orders in the inbox folder. Finalised reports go to the outbox folder as report.pdf, images, '
              'result.json and a FHIR R4 bundle (fhir.json), matched by UHID. Point both folders at a shared folder if OPERAI Clinic runs on another computer.',
              style: TextStyle(color: t.inkMuted)),
          const SizedBox(height: sp3),
          Wrap(spacing: sp4, runSpacing: sp4, crossAxisAlignment: WrapCrossAlignment.end, children: [
            _folder('Orders inbox', app.store.inbox, (v) => s.operaiInbox = v),
            _folder('Results outbox', app.store.outbox, (v) => s.operaiOutbox = v),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Checkbox(value: s.autoSendToClinic, onChanged: (v) => setState(() { s.autoSendToClinic = v ?? true; save(); })),
              const Text('Send to OPERAI Clinic automatically when a report is finalised'),
            ]),
          ]),
        ]),
      ),
      Panel(
        title: 'Data and backup',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText('Data folder: ${app.store.dir}', style: const TextStyle(fontFamily: monoFont, fontSize: 13)),
          Text('Everything is stored here: endoscopy.db, images/, videos/, reports/, exports/. Copy this whole folder to back up.', style: TextStyle(color: t.inkMuted)),
          const SizedBox(height: sp3),
          Wrap(spacing: sp3, runSpacing: sp3, children: [
            OutlinedButton(onPressed: () => openWithSystem(app.store.dir), child: const Text('Open data folder')),
            OutlinedButton(onPressed: () => toast(context, 'Database backup saved: ${app.store.backupDb()}'), child: const Text('Back up database now')),
            OutlinedButton(
              onPressed: () async {
                final d = await FilePicker.getDirectoryPath(dialogTitle: 'Choose a new data folder');
                if (d == null) return;
                await Store.setLocation(d);
                if (context.mounted) toast(context, 'Data folder will be $d from the next start. Copy the current folder there first to keep your records.');
              },
              child: const Text('Use a different data folder…'),
            ),
            OutlinedButton(
              onPressed: () async {
                if (!await confirmDialog(context, 'Add 580 synthetic demonstration procedures (fake UHIDs starting DEMO-)?', ok: 'Add demo data')) return;
                app.store.saveAll(demoData(s));
                app.changed();
                if (context.mounted) toast(context, 'Demo data added');
              },
              child: const Text('Load demo data'),
            ),
            OutlinedButton(
              onPressed: () async {
                final demo = app.store.procs.where((p) => p.uhid.startsWith('DEMO-')).toList();
                if (demo.isEmpty || !await confirmDialog(context, 'Remove ${demo.length} demo procedures?', ok: 'Remove')) return;
                for (final p in demo) {
                  app.store.delete(p);
                }
                app.changed();
              },
              child: const Text('Remove demo data'),
            ),
          ]),
        ]),
      ),
      Panel(
        title: 'About',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('OPERAI Endoscopy — capture, reporting and quality monitoring for colonoscopy, EGD, ERCP and EUS.'),
          const SizedBox(height: sp2),
          Text('Not a certified medical device (no CDSCO, CE or FDA clearance). Use it as a documentation and audit aid alongside approved systems. '
              'Check local data-protection rules (DPDP Act 2023) before storing patient identifiers.',
              style: TextStyle(color: t.danger)),
          const SizedBox(height: sp2),
          Text('Quality standards: ASGE/ACG 2024 (colonoscopy), ASGE/ACG 2026 (ERCP), ACG/ASGE 2025 (EUS), ESGE 2016 and ASGE/ACG 2025 (EGD; marked "verify"). '
              'Adverse events: AGREE classification with the AIG-AGREE economic suffix (Katrevula et al., Endosc Int Open 2024).',
              style: TextStyle(color: t.inkMuted, fontSize: 12)),
          TextButton(
            onPressed: () async {
              final txt = [
                for (final f in ['Inter-OFL.txt', 'JetBrainsMono-OFL.txt', 'DejaVu-LICENSE.txt']) '== $f ==\n${await rootBundle.loadString('assets/fonts/licenses/$f')}'
              ].join('\n\n');
              if (!context.mounted) return;
              showLicensePage(context: context, applicationName: 'OPERAI Endoscopy', applicationLegalese: 'Fonts: Inter and JetBrains Mono (SIL OFL 1.1), DejaVu Sans (Bitstream Vera licence).\n\n${txt.substring(0, txt.length.clamp(0, 600))}…');
            },
            child: const Text('Open-source licences'),
          ),
        ]),
      ),
    ]);
  }

  Widget _folder(String label, String value, void Function(String) set) => LabeledField(
        label,
        Row(children: [
          Expanded(child: Text(value, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: monoFont, fontSize: 12))),
          TextButton(
            onPressed: () async {
              final d = await FilePicker.getDirectoryPath(dialogTitle: label);
              if (d != null) {
                set(d);
                save('$label: $d');
                setState(() {});
              }
            },
            child: const Text('Change'),
          ),
          TextButton(onPressed: () => openWithSystem(value), child: const Text('Open')),
        ]),
        width: 520,
      );
}
