// Printed procedure report (A4 PDF) with header, patient block, structured details, images, findings and signature.
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'models.dart';
import 'schema.dart';
import 'store.dart';

List<(String, String)> summaryLines(Procedure p) {
  final out = <(String, String)>[];
  for (final fd in [...commonFields, ...procFields[p.type]!]) {
    if (!fd.visible(p)) continue;
    final raw = p.f[fd.k];
    if (raw == null || '$raw'.isEmpty) continue;
    var v = fd.display(raw);
    if (fd.k.endsWith('_min') && !fd.l.contains('(min)')) v = '$v min';
    out.add((fd.l, v));
  }
  return out;
}

Future<Uint8List> buildReportPdf(Store store, Procedure p) async {
  final s = store.settings;
  final base = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: base, bold: bold), title: '${procTypes[p.type]!.name} report ${p.uhid}');
  const brand = PdfColor.fromInt(0xFF3735B0), muted = PdfColor.fromInt(0xFF4E5570), line = PdfColor.fromInt(0xFFD9DCEA);

  pw.MemoryImage? logo;
  if (s.logoFile.isNotEmpty && File(s.logoFile).existsSync()) logo = pw.MemoryImage(File(s.logoFile).readAsBytesSync());
  final imgs = store.images(p.id).where((i) => i.inReport && File(store.abs(i.file)).existsSync()).take(s.reportImages).toList();
  final cols = imgs.length <= 4 ? 2 : imgs.length > 9 ? 4 : 3;

  pw.Widget h4(String t) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10, bottom: 4),
        padding: const pw.EdgeInsets.only(bottom: 2),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: line))),
        child: pw.Text(t, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: brand, fontSize: 11)),
      );
  pw.Widget kv(List<(String, String)> items) => pw.Wrap(
        spacing: 14,
        runSpacing: 3,
        children: items
            .map((e) => pw.SizedBox(
                width: 165,
                child: pw.RichText(
                    text: pw.TextSpan(children: [
                  pw.TextSpan(text: '${e.$1}: ', style: const pw.TextStyle(color: muted, fontSize: 9)),
                  pw.TextSpan(text: e.$2, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                ]))))
            .toList(),
      );
  final intra = p.aes.where((a) => a.timing == 'intra').toList();

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    footer: (c) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 8),
      padding: const pw.EdgeInsets.only(top: 3),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: line))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('OPERAI Endoscopy · ${p.isFinal ? 'Final report' : 'DRAFT – not finalised'} · ID ${p.id}', style: const pw.TextStyle(fontSize: 7.5, color: muted)),
        pw.Text('Page ${c.pageNumber} of ${c.pagesCount}', style: const pw.TextStyle(fontSize: 7.5, color: muted)),
      ]),
    ),
    build: (c) => [
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: brand, width: 2))),
        child: pw.Row(children: [
          if (logo != null) pw.Container(height: 50, width: 130, margin: const pw.EdgeInsets.only(right: 12), child: pw.Image(logo, fit: pw.BoxFit.contain)),
          pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(s.hospital.isEmpty ? 'Endoscopy Unit' : s.hospital, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: brand)),
            if (s.address.isNotEmpty || s.phone.isNotEmpty)
              pw.Text([s.address, s.phone].where((x) => x.isNotEmpty).join(' · '), style: const pw.TextStyle(fontSize: 9, color: muted)),
            pw.Text('${procTypes[p.type]!.name} report · ${p.site}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          ])),
        ]),
      ),
      pw.SizedBox(height: 6),
      kv([
        ('Patient', p.name.isEmpty ? '—' : p.name), ('UHID', p.uhid), ('Age / Sex', '${p.age ?? '—'} / ${p.sex.isEmpty ? '—' : p.sex}'),
        ('Date', '${p.date} ${p.time}'), ('Endoscopist', p.endoscopist), ('Assistant', p.assistant.isEmpty ? '—' : p.assistant),
        ('Referred by', p.referrer.isEmpty ? '—' : p.referrer),
      ]),
      h4('Procedure details'),
      kv(summaryLines(p)),
      if (p.aiSummary.isNotEmpty)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4),
          child: pw.Text('${p.aiSummary} AI is an aid only; all findings were assessed by the endoscopist.', style: pw.TextStyle(fontSize: 8.5, color: muted, fontStyle: pw.FontStyle.italic)),
        ),
      if (imgs.isNotEmpty) ...[
        h4('Images'),
        pw.GridView(
          crossAxisCount: cols,
          crossAxisSpacing: 6,
          mainAxisSpacing: 6,
          childAspectRatio: 0.82,
          children: [
            for (var i = 0; i < imgs.length; i++)
              pw.Column(children: [
                pw.Expanded(
                    child: pw.Container(
                        color: PdfColors.black,
                        alignment: pw.Alignment.center,
                        child: pw.Image(pw.MemoryImage(File(store.abs(imgs[i].file)).readAsBytesSync()), fit: pw.BoxFit.contain))),
                pw.SizedBox(height: 2),
                pw.Text('${i + 1}. ${imgs[i].tag}', style: const pw.TextStyle(fontSize: 8)),
              ]),
          ],
        ),
      ],
      if (fs(p, 'findings').isNotEmpty) ...[h4('Findings'), pw.Text(fs(p, 'findings'), style: const pw.TextStyle(fontSize: 10))],
      if (fs(p, 'diagnosis').isNotEmpty) ...[h4('Diagnosis / impression'), pw.Text(fs(p, 'diagnosis'), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))],
      if (fs(p, 'recommendations').isNotEmpty) ...[h4('Recommendations'), pw.Text(fs(p, 'recommendations'), style: const pw.TextStyle(fontSize: 10))],
      if (intra.isNotEmpty) ...[
        h4('Intra-procedural events'),
        ...intra.map((a) => pw.Text('${a.type} (AGREE ${a.label})${a.notes.isEmpty ? '' : ' – ${a.notes}'}', style: const pw.TextStyle(fontSize: 10))),
      ],
      pw.SizedBox(height: 30),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Report time: ${p.finalised != null ? DateTime.fromMillisecondsSinceEpoch(p.finalised!).toString().substring(0, 16) : 'not finalised'}',
            style: const pw.TextStyle(fontSize: 9, color: muted)),
        pw.Column(children: [
          pw.Container(width: 170, decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: muted)))),
          pw.Text(p.endoscopist, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          pw.Text('Endoscopist', style: const pw.TextStyle(fontSize: 8, color: muted)),
        ]),
      ]),
    ],
  ));
  return doc.save();
}

/// Writes `reports/year/date_uhid_type.pdf` and returns its absolute path.
Future<String> saveReportPdf(Store store, Procedure p) async {
  final bytes = await buildReportPdf(store, p);
  final rel = '${store.mediaFolder(p, 'reports')}/${p.date}_${p.uhid}_${procTypes[p.type]!.short}.pdf'.replaceAll(' ', '_');
  File(store.abs(rel)).writeAsBytesSync(bytes);
  return store.abs(rel);
}
