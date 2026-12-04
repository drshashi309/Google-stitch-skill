import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../models.dart';
import '../schema.dart';
import '../theme.dart';
import '../widgets.dart';
import 'report.dart';

/// 24-hour review and 30-day telephone follow-up worklists, as in the AIG adverse-event audit.
class FollowupScreen extends StatefulWidget {
  final AppState app;
  const FollowupScreen(this.app, {super.key});
  @override
  State<FollowupScreen> createState() => _FollowupScreenState();
}

class _FollowupScreenState extends State<FollowupScreen> {
  AppState get app => widget.app;

  Future<void> _do(Procedure p, String which, String status) async {
    var notes = '';
    if (status != 'unreachable') {
      final n = await promptDialog(context, 'Notes (optional)');
      if (n == null) return;
      notes = n;
    }
    if (which == 'fu24') {
      p.fu24 = FollowUp(status: status, date: today(), notes: notes);
    } else {
      recordFu30(p, status, notes);
    }
    app.changed(p);
    if (status == 'ae') {
      app.open(p, Screen.report);
      if (mounted) toast(context, 'Record the adverse event in the report');
    }
    setState(() {});
  }

  Widget _table(List<Procedure> rows, String which) {
    if (rows.isEmpty) return const EmptyNote('Nothing due.');
    rows.sort((a, b) => a.date.compareTo(b.date));
    return SimpleTable(
      headers: const ['Date', 'Type', 'Patient', 'Phone', 'Endoscopist', 'Centre', ''],
      widths: const {0: 110, 1: 70, 6: 380},
      rows: [
        for (final p in rows)
          [
            Text(p.date), TypeTag(p.type, procTypes[p.type]!.short),
            Text('${p.uhid}  ${p.name}', style: const TextStyle(fontFamily: monoFont, fontSize: 13)),
            Text(p.phone), Text(p.endoscopist), Text(p.site),
            which.isEmpty
                ? TextButton(onPressed: () => app.open(p, Screen.report), child: const Text('Open'))
                : Wrap(spacing: 4, children: [
                    FilledButton.tonal(onPressed: () => _do(p, which, 'ok'), child: const Text('No problems')),
                    OutlinedButton(onPressed: () => _do(p, which, 'ae'), child: const Text('Adverse event…')),
                    TextButton(onPressed: () => _do(p, which, 'unreachable'), child: const Text('Unreachable')),
                  ]),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = app.fuDue();
    return ListView(padding: const EdgeInsets.all(sp6), children: [
      Panel(title: '24-hour review due (last 7 days)', child: _table(d.d24, 'fu24')),
      Panel(title: '30-day telephone follow-up due (30–90 days)', child: _table(d.d30, 'fu30')),
      Panel(title: 'Coming up in the next 7 days', child: _table(d.soon, '')),
      Text('AIG model: review every patient at 24 hours, then call at 30 days and check records for admissions, '
          'repeat procedures and deaths. Grade each event with AGREE plus the AIG economic suffix.',
          style: TextStyle(color: context.tok.inkMuted, fontSize: 12)),
    ]);
  }
}
