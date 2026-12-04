// Shared form and table widgets.
import 'package:material_ui/material_ui.dart';
import 'theme.dart';

/// Label-above-input field (OPERAI Field component).
class LabeledField extends StatelessWidget {
  final String label;
  final Widget child;
  final bool required, auto, missing;
  final double width;
  const LabeledField(this.label, this.child, {super.key, this.required = false, this.auto = false, this.missing = false, this.width = 240});
  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    return SizedBox(
      width: width,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: label),
          if (auto) TextSpan(text: '  auto', style: TextStyle(color: t.primary, fontWeight: FontWeight.w600)),
          if (required) TextSpan(text: ' *', style: TextStyle(color: t.dangerSolid)),
        ]), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: missing ? t.danger : t.inkMuted)),
        const SizedBox(height: 4),
        child,
      ]),
    );
  }
}

class TextIn extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final bool numeric, multiline, mono;
  final String? hint;
  const TextIn(this.value, this.onChanged, {super.key, this.numeric = false, this.multiline = false, this.mono = false, this.hint});
  @override
  Widget build(BuildContext context) => TextFormField(
        initialValue: value,
        onChanged: onChanged,
        keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : (multiline ? TextInputType.multiline : TextInputType.text),
        minLines: multiline ? 3 : 1,
        maxLines: multiline ? 8 : 1,
        style: mono ? const TextStyle(fontFamily: monoFont, fontSize: 13) : const TextStyle(fontSize: 14),
        decoration: InputDecoration(hintText: hint),
      );
}

class SelectIn extends StatelessWidget {
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  const SelectIn(this.value, this.options, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) {
    final opts = options.any((o) => o.$1 == value) ? options : [...options, (value, value)];
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      isDense: true,
      style: TextStyle(fontSize: 14, color: context.tok.ink, fontFamily: 'Inter'),
      items: [for (final o in opts) DropdownMenuItem(value: o.$1, child: Text(o.$2, overflow: TextOverflow.ellipsis))],
      onChanged: (v) => onChanged(v ?? ''),
    );
  }
}

/// Plain data table with a sticky-looking header row, hairline separators and optional cell colours.
class SimpleTable extends StatelessWidget {
  final List<String> headers;
  final List<List<Widget>> rows;
  final Map<int, double> widths;
  final Set<int> numeric;
  const SimpleTable({super.key, required this.headers, required this.rows, this.widths = const {}, this.numeric = const {}});
  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    Widget cell(Widget w, int i, {bool head = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          alignment: numeric.contains(i) ? Alignment.centerRight : Alignment.centerLeft,
          child: head ? DefaultTextStyle.merge(style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.inkMuted), child: w) : w,
        );
    return Table(
      columnWidths: {for (final e in widths.entries) e.key: FixedColumnWidth(e.value)},
      defaultColumnWidth: const FlexColumnWidth(),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: BorderSide(color: t.border)),
      children: [
        TableRow(decoration: BoxDecoration(color: t.surface200), children: [for (var i = 0; i < headers.length; i++) cell(Text(headers[i]), i, head: true)]),
        for (final r in rows) TableRow(children: [for (var i = 0; i < r.length; i++) cell(r[i], i)]),
      ],
    );
  }
}

class EmptyNote extends StatelessWidget {
  final String text;
  const EmptyNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.all(sp3), child: Text(text, style: TextStyle(color: context.tok.inkMuted)));
}
