// OPERAI Endoscopy: native desktop capture, reporting and quality monitoring for colonoscopy, EGD, ERCP and EUS.
// Part of the OPERAI family; links to OPERAI Clinic by UHID (see INTEGRATION.md).
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'app_state.dart';
import 'operai_link.dart';
import 'screens/capture.dart';
import 'screens/followup.dart';
import 'screens/quality.dart';
import 'screens/report.dart';
import 'screens/settings.dart';
import 'screens/worklist.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final a = parseArgs(args);
  final store = await Store.open(dataDir: a['data']);
  final app = AppState(store);
  // Launched from OPERAI Clinic for a patient: open a new procedure straight away.
  final o = orderFromArgs(a);
  if (o != null) {
    final existing = o.orderId.isEmpty ? null : store.procs.where((p) => p.orderId == o.orderId).firstOrNull;
    app.open(existing ?? app.create(procedureFromOrder(o, store.settings)), Screen.capture);
  }
  runApp(EndoApp(app));
}

class EndoApp extends StatelessWidget {
  final AppState app;
  const EndoApp(this.app, {super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'OPERAI Endoscopy',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Tok.light),
        home: Shell(app),
      );
}

class Shell extends StatefulWidget {
  final AppState app;
  const Shell(this.app, {super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final captureKey = GlobalKey<CaptureScreenState>();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// Foot pedal / keyboard: capture and record keys work whenever the capture screen is open.
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || widget.app.tab != Screen.capture) return false;
    final name = e.logicalKey.keyLabel.toUpperCase();
    final s = widget.app.s;
    if (name == s.captureKey.toUpperCase()) {
      captureKey.currentState?.capture();
      return true;
    }
    if (name == s.recordKey.toUpperCase()) {
      captureKey.currentState?.toggleRecord();
      return true;
    }
    if (name == s.aiKey.toUpperCase()) {
      widget.app.ai.toggle();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.app,
        builder: (context, _) {
          final app = widget.app;
          final t = context.tok;
          final due = app.fuDue();
          final nDue = due.d24.length + due.d30.length;
          final items = [
            (Screen.worklist, 'Worklist', Icons.list_alt_outlined, app.orders.isNotEmpty ? '${app.orders.length}' : ''),
            (Screen.capture, 'Capture', Icons.videocam_outlined, ''),
            (Screen.report, 'Report', Icons.description_outlined, ''),
            (Screen.followup, 'Follow-up', Icons.phone_in_talk_outlined, nDue > 0 ? '$nDue' : ''),
            (Screen.quality, 'Quality', Icons.insights_outlined, ''),
            (Screen.settings, 'Settings', Icons.settings_outlined, ''),
          ];
          final body = switch (app.tab) {
            Screen.worklist => WorklistScreen(app),
            Screen.capture => Theme(data: buildTheme(Tok.ot, dark: true), child: CaptureScreen(app, key: captureKey)),
            Screen.report => ReportScreen(app),
            Screen.followup => FollowupScreen(app),
            Screen.quality => QualityScreen(app),
            Screen.settings => SettingsScreen(app),
          };
          return Scaffold(
            body: Column(children: [
              Container(
                height: 64,
                padding: const EdgeInsets.symmetric(horizontal: sp6),
                decoration: BoxDecoration(color: t.surface, border: Border(bottom: BorderSide(color: t.border))),
                child: Row(children: [
                  const OperaiMark(size: 32),
                  const SizedBox(width: sp3),
                  Text('OPERAI', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: t.ink, letterSpacing: -0.4)),
                  const SizedBox(width: 6),
                  Text('Endoscopy', style: TextStyle(fontSize: 18, color: t.inkMuted)),
                  const SizedBox(width: sp6),
                  for (final it in items)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: _NavButton(
                          label: it.$2, icon: it.$3, badge: it.$4, active: app.tab == it.$1, onTap: () => app.go(it.$1)),
                    ),
                  const Spacer(),
                  if (app.cur != null)
                    Flexible(
                      child: Text('${app.cur!.uhid} · ${app.cur!.name}',
                          overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: monoFont, fontSize: 13, color: t.inkMuted)),
                    ),
                  const SizedBox(width: sp3),
                  Text(app.s.hospital.isEmpty ? 'Set hospital in Settings' : app.s.hospital, style: TextStyle(color: t.inkMuted, fontSize: 12)),
                ]),
              ),
              Expanded(child: body),
            ]),
          );
        },
      );
}

class _NavButton extends StatelessWidget {
  final String label, badge;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _NavButton({required this.label, required this.icon, required this.badge, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    return Material(
      color: active ? t.primaryTint : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Icon(icon, size: 20, color: active ? t.primaryStrong : t.inkMuted),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: active ? t.primaryStrong : t.ink)),
            if (badge.isNotEmpty) ...[const SizedBox(width: 6), Badge2(badge, kind: BadgeKind.warning)],
          ]),
        ),
      ),
    );
  }
}

/// Stand-in for the OPERAI glass-ring mark (replace with assets/Logos/operai-mark.png when bundled).
class OperaiMark extends StatelessWidget {
  final double size;
  const OperaiMark({super.key, this.size = 32});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(colors: [Color(0xFF9EE8FC), Color(0xFF6B8CFF), Color(0xFF8B5CF6), Color(0xFFE8B9FC), Color(0xFF9EE8FC)]),
        ),
        child: Center(child: Container(width: size * 0.5, height: size * 0.5, decoration: BoxDecoration(shape: BoxShape.circle, color: context.tok.surface))),
      );
}
