// OPERAI design tokens (from the OPERAI Design System, tokens.json v3).
// Light = OPERAI Clinic screens. OT (graphite) = the capture screen, so video colours stay true.
import 'package:material_ui/material_ui.dart';

class Tok {
  final Color primary, primaryStrong, primaryTint, onPrimary;
  final Color surface100, surface, surface200, ink, inkMuted, border, borderStrong;
  final Color success, successTint, warning, warningTint, danger, dangerTint, dangerSolid;
  final Color rec, onRec, ai, aiTint;
  const Tok({
    required this.primary, required this.primaryStrong, required this.primaryTint, required this.onPrimary,
    required this.surface100, required this.surface, required this.surface200, required this.ink,
    required this.inkMuted, required this.border, required this.borderStrong, required this.success,
    required this.successTint, required this.warning, required this.warningTint, required this.danger,
    required this.dangerTint, required this.dangerSolid, required this.rec, required this.onRec,
    required this.ai, required this.aiTint,
  });

  static const light = Tok(
    primary: Color(0xFF4C4DDC), primaryStrong: Color(0xFF3735B0), primaryTint: Color(0xFFECEBFF), onPrimary: Color(0xFFFFFFFF),
    surface100: Color(0xFFF5F6FB), surface: Color(0xFFFFFFFF), surface200: Color(0xFFECEEF6), ink: Color(0xFF10142B),
    inkMuted: Color(0xFF4E5570), border: Color(0xFFD9DCEA), borderStrong: Color(0xFF8A90AA),
    success: Color(0xFF155E30), successTint: Color(0xFFE7F4EC), warning: Color(0xFF7A4206), warningTint: Color(0xFFFFF1DE),
    danger: Color(0xFF8F1D14), dangerTint: Color(0xFFFDECEA), dangerSolid: Color(0xFFB42318),
    rec: Color(0xFFC0261B), onRec: Color(0xFFFFFFFF), ai: Color(0xFF6232C9), aiTint: Color(0xFFEFE8FF),
  );
  static const ot = Tok(
    primary: Color(0xFF62D2C3), primaryStrong: Color(0xFF9BE6DC), primaryTint: Color(0xFF123A36), onPrimary: Color(0xFF06201D),
    surface100: Color(0xFF0E1013), surface: Color(0xFF16191E), surface200: Color(0xFF1E2228), ink: Color(0xFFEEF1F4),
    inkMuted: Color(0xFFA3ABB6), border: Color(0xFF2A2F37), borderStrong: Color(0xFF6B7480),
    success: Color(0xFF8FE0AE), successTint: Color(0xFF123322), warning: Color(0xFFF7C98B), warningTint: Color(0xFF3A2508),
    danger: Color(0xFFF5AAA3), dangerTint: Color(0xFF3D1512), dangerSolid: Color(0xFFF08A80),
    rec: Color(0xFFFF5A4D), onRec: Color(0xFF1A0503), ai: Color(0xFFC4A8FF), aiTint: Color(0xFF2A1F4A),
  );

  // Procedure-type identity colours (brand palette, never status).
  static const typeColor = {
    'colon': Color(0xFF6B8CFF), 'egd': Color(0xFF8B5CF6), 'ercp': Color(0xFF2EA8C7), 'eus': Color(0xFFB06BD6),
  };
}

const double sp1 = 4, sp2 = 8, sp3 = 12, sp4 = 16, sp5 = 20, sp6 = 24;
const double controlMd = 44, controlLg = 48, recordButton = 72;
const String monoFont = 'JetBrains Mono';

ThemeData buildTheme(Tok t, {bool dark = false}) {
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: t.primary, onPrimary: t.onPrimary, primaryContainer: t.primaryTint, onPrimaryContainer: t.primaryStrong,
    secondary: t.primary, onSecondary: t.onPrimary, error: t.dangerSolid, onError: Colors.white,
    surface: t.surface, onSurface: t.ink, surfaceContainerLowest: t.surface, surfaceContainerLow: t.surface100,
    surfaceContainer: t.surface200, surfaceContainerHigh: t.surface200, outline: t.borderStrong, outlineVariant: t.border,
  );
  final r8 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: t.surface100,
    dividerColor: t.border,
    textTheme: TextTheme(
      titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: t.ink, letterSpacing: -0.2),
      titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink),
      bodyMedium: TextStyle(fontSize: 14, color: t.ink),
      bodyLarge: TextStyle(fontSize: 14, color: t.ink),
      labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.inkMuted),
      bodySmall: TextStyle(fontSize: 12, color: t.inkMuted),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: t.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: t.borderStrong)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: t.borderStrong)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: t.primary, width: 2)),
      labelStyle: TextStyle(color: t.inkMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, controlMd), shape: r8)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, controlMd), shape: r8, side: BorderSide(color: t.borderStrong), foregroundColor: t.primary)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: r8)),
    dialogTheme: DialogThemeData(backgroundColor: t.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    extensions: [TokExt(t)],
  );
}

class TokExt extends ThemeExtension<TokExt> {
  final Tok t;
  const TokExt(this.t);
  @override
  TokExt copyWith() => this;
  @override
  TokExt lerp(TokExt? other, double tt) => other ?? this;
}

extension TokCtx on BuildContext {
  Tok get tok => Theme.of(this).extension<TokExt>()!.t;
}

/// Panel: surface, radius-lg, 1 px border, padding space-5, no shadow.
class Panel extends StatelessWidget {
  final String? title;
  final Widget child;
  final List<Widget> actions;
  final EdgeInsets padding;
  const Panel({super.key, this.title, required this.child, this.actions = const [], this.padding = const EdgeInsets.all(sp5)});
  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    return Container(
      margin: const EdgeInsets.only(bottom: sp5),
      padding: padding,
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: t.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (title != null || actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: sp3),
            child: Row(children: [
              if (title != null) Expanded(child: Text(title!, style: Theme.of(context).textTheme.titleMedium)),
              ...actions,
            ]),
          ),
        child,
      ]),
    );
  }
}

enum BadgeKind { neutral, success, warning, danger, ai, primary }

/// Badge: tint background + status text, always with a word.
class Badge2 extends StatelessWidget {
  final String text;
  final BadgeKind kind;
  const Badge2(this.text, {super.key, this.kind = BadgeKind.neutral});
  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    final (bg, fg) = switch (kind) {
      BadgeKind.success => (t.successTint, t.success),
      BadgeKind.warning => (t.warningTint, t.warning),
      BadgeKind.danger => (t.dangerTint, t.danger),
      BadgeKind.ai => (t.aiTint, t.ai),
      BadgeKind.primary => (t.primaryTint, t.primaryStrong),
      BadgeKind.neutral => (t.surface200, t.inkMuted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
    );
  }
}

class TypeTag extends StatelessWidget {
  final String type, label;
  const TypeTag(this.type, this.label, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: Tok.typeColor[type], borderRadius: BorderRadius.circular(6)),
        child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF10142B))),
      );
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, width: 520, duration: const Duration(seconds: 3)));
}

Future<bool> confirmDialog(BuildContext context, String msg, {String ok = 'OK'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(content: Text(msg), actions: [
      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
    ]),
  );
  return r ?? false;
}

Future<String?> promptDialog(BuildContext context, String title, {String initial = ''}) async {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 420, child: TextField(controller: c, autofocus: true, maxLines: 3)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
      ],
    ),
  );
}
