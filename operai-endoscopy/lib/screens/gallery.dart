import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../schema.dart';
import '../theme.dart';

class Gallery extends StatelessWidget {
  final AppState app;
  final bool compact;
  const Gallery(this.app, {super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    final p = app.cur;
    if (p == null || app.imgs.isEmpty) return Text('No images yet.', style: TextStyle(color: t.inkMuted));
    final tags = landmarks[p.type]!;
    return Wrap(spacing: sp2, runSpacing: sp2, children: [
      for (var i = 0; i < app.imgs.length; i++)
        Builder(builder: (context) {
          final im = app.imgs[i];
          final f = File(app.store.abs(im.file));
          return Container(
            width: compact ? 160 : 200,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: t.surface200,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: im.inReport ? t.primary : t.border, width: im.inReport ? 2 : 1),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              GestureDetector(
                onTap: () => showDialog(
                  context: context,
                  builder: (c) => Dialog(
                    backgroundColor: Colors.black,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: f.existsSync() ? Image.file(f) : const SizedBox(height: 200)),
                      Padding(padding: const EdgeInsets.all(8), child: Text('${i + 1}. ${im.tag}', style: const TextStyle(color: Colors.white))),
                    ]),
                  ),
                ),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: f.existsSync() ? Image.file(f, fit: BoxFit.cover, cacheWidth: 400) : Container(color: Colors.black),
                  ),
                ),
              ),
              DropdownButton<String>(
                value: im.tag,
                isExpanded: true,
                isDense: true,
                style: TextStyle(fontSize: 12, color: t.ink),
                items: [...tags, if (!tags.contains(im.tag)) im.tag].map((x) => DropdownMenuItem(value: x, child: Text(x, overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) {
                  im.tag = v ?? im.tag;
                  app.store.saveImage(im);
                  app.derive();
                },
              ),
              Row(children: [
                SizedBox(
                  height: 28,
                  width: 28,
                  child: Checkbox(
                    value: im.inReport,
                    onChanged: (v) {
                      im.inReport = v ?? false;
                      app.store.saveImage(im);
                      app.changed();
                    },
                  ),
                ),
                Text('In report', style: TextStyle(fontSize: 12, color: t.inkMuted)),
                const Spacer(),
                Text('#${i + 1}', style: TextStyle(fontSize: 12, color: t.inkMuted)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Delete image',
                  icon: Icon(Icons.delete_outline, size: 18, color: t.dangerSolid),
                  onPressed: () async {
                    if (await confirmDialog(context, 'Delete this image?', ok: 'Delete')) app.deleteImage(im);
                  },
                ),
              ]),
            ]),
          );
        }),
    ]);
  }
}
