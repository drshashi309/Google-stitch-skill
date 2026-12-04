// Link with OPERAI Clinic. Contract documented in INTEGRATION.md.
//  IN : (a) command line  operai_endoscopy.exe --uhid=OP-000231 --name="..." --age=58 --sex=M --type=colon --order=ORD-1
//       (b) order files   <inbox>/*.json  (one JSON object per order)
//  OUT: on finalise, a folder per procedure in <outbox>:  <date>_<uhid>_<id>/
//       report.pdf, images/*.jpg, result.json (flat, all fields) and fhir.json (FHIR R4 transaction Bundle)
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as pth;
import 'models.dart';
import 'schema.dart';
import 'store.dart';

const contractVersion = '1.0';
const uhidSystem = 'urn:operai:uhid';
const typeSystem = 'urn:operai:endoscopy-procedure';

/// Parses --key=value command-line arguments.
Map<String, String> parseArgs(List<String> args) {
  final m = <String, String>{};
  for (final a in args) {
    final r = RegExp(r'^--([\w-]+)=(.*)$').firstMatch(a);
    if (r != null) m[r.group(1)!] = r.group(2)!;
  }
  return m;
}

ClinicOrder? orderFromArgs(Map<String, String> a) {
  if ((a['uhid'] ?? '').isEmpty) return null;
  return ClinicOrder.fromJson({...a, 'procedure': a['type'] ?? 'colon', 'orderId': a['order'] ?? ''}, '');
}

List<ClinicOrder> readOrders(Store store) {
  final d = Directory(store.inbox);
  if (!d.existsSync()) return [];
  final out = <ClinicOrder>[];
  for (final f in d.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.json'))) {
    try {
      final j = jsonDecode(f.readAsStringSync());
      if (j is Map<String, dynamic>) {
        final o = ClinicOrder.fromJson(j, f.path);
        if (o.uhid.isNotEmpty && procTypes.containsKey(o.type)) out.add(o);
      }
    } catch (_) {/* half-written file: try again on next refresh */}
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

void markOrderUsed(Store store, ClinicOrder o) {
  if (o.file.isEmpty) return;
  final f = File(o.file);
  if (!f.existsSync()) return;
  final done = Directory(pth.join(store.inbox, 'done'))..createSync(recursive: true);
  f.renameSync(pth.join(done.path, pth.basename(o.file)));
}

Procedure procedureFromOrder(ClinicOrder o, AppSettings s) => Procedure(
      type: o.type, uhid: o.uhid, name: o.name, age: o.age, sex: o.sex, phone: o.phone, referrer: o.referrer,
      site: o.site.isNotEmpty ? o.site : (s.sites.isNotEmpty ? s.sites.first : ''),
      endoscopist: o.endoscopist.isNotEmpty ? o.endoscopist : (s.endoscopists.isNotEmpty ? s.endoscopists.first : ''),
      date: o.date.isNotEmpty ? o.date : null, orderId: o.orderId,
    );

/// Flat result: everything OPERAI Clinic needs for the patient timeline and quality dashboards.
Map<String, dynamic> resultJson(Procedure p, List<String> imageFiles, String pdf) => {
      'contract': contractVersion,
      'source': 'OPERAI Endoscopy',
      'procedureId': p.id,
      'orderId': p.orderId,
      'uhid': p.uhid,
      'name': p.name,
      'age': p.age,
      'sex': p.sex,
      'type': p.type,
      'typeName': procTypes[p.type]!.name,
      'date': p.date,
      'time': p.time,
      'site': p.site,
      'endoscopist': p.endoscopist,
      'assistant': p.assistant,
      'status': p.status,
      'finalisedAt': p.finalised == null ? null : DateTime.fromMillisecondsSinceEpoch(p.finalised!).toIso8601String(),
      'fields': p.f,
      'fieldLabels': {for (final k in p.f.keys) k: fieldOf(p.type, k)?.l ?? k},
      'adverseEvents': p.aes.map((a) => a.toJson()..['aigAgree'] = a.label).toList(),
      'followUp': {'h24': p.fu24.toJson(), 'd30': p.fu30.toJson()},
      'report': pdf,
      'images': imageFiles,
      'videos': p.videos.map((v) => v.toJson()).toList(),
    };

String _gender(String sex) => sex == 'M' ? 'male' : sex == 'F' ? 'female' : 'unknown';

/// FHIR R4 transaction Bundle: Patient (conditional on UHID), Procedure, DiagnosticReport,
/// Observation per recorded field, Media per image. Binary files are referenced by relative path.
Map<String, dynamic> fhirBundle(Procedure p, List<(String file, String tag)> images, String pdf) {
  final pat = 'urn:uuid:patient-${p.id}', proc = 'urn:uuid:procedure-${p.id}', rep = 'urn:uuid:report-${p.id}';
  final when = '${p.date}T${p.time.isEmpty ? '00:00' : p.time}:00';
  final code = {
    'coding': [
      {'system': typeSystem, 'code': p.type, 'display': procTypes[p.type]!.name}
    ],
    'text': procTypes[p.type]!.name,
  };
  final ind = fieldOf(p.type, 'indication')!.display(p.f['indication']);
  final entries = <Map<String, dynamic>>[];
  void add(String fullUrl, Map<String, dynamic> res, Map<String, dynamic> request) =>
      entries.add({'fullUrl': fullUrl, 'resource': res, 'request': request});

  add(pat, {
    'resourceType': 'Patient',
    'identifier': [
      {'system': uhidSystem, 'value': p.uhid}
    ],
    if (p.name.isNotEmpty) 'name': [{'text': p.name}],
    'gender': _gender(p.sex),
    if (p.phone.isNotEmpty) 'telecom': [{'system': 'phone', 'value': p.phone}],
  }, {'method': 'PUT', 'url': 'Patient?identifier=$uhidSystem|${Uri.encodeComponent(p.uhid)}'});

  final obsRefs = <Map<String, String>>[];
  var i = 0;
  for (final fd in [...commonFields, ...procFields[p.type]!, ...outcomeFields.where((f) => f.t != FT.ta)]) {
    final v = p.f[fd.k];
    if (v == null || '$v'.isEmpty || !fd.visible(p)) continue;
    final url = 'urn:uuid:obs-${p.id}-${i++}';
    obsRefs.add({'reference': url});
    final value = (fd.t == FT.num && v is num)
        ? {'valueQuantity': {'value': v, if (fd.l.contains('(min)')) 'unit': 'min'}}
        : {'valueString': fd.display(v)};
    add(url, {
      'resourceType': 'Observation',
      'status': 'final',
      'code': {
        'coding': [
          {'system': '$typeSystem/field', 'code': fd.k, 'display': fd.l}
        ],
        'text': fd.l,
      },
      'subject': {'reference': pat},
      'partOf': [{'reference': proc}],
      'effectiveDateTime': when,
      ...value,
    }, {'method': 'POST', 'url': 'Observation'});
  }

  final mediaRefs = <Map<String, dynamic>>[];
  for (var k = 0; k < images.length; k++) {
    final url = 'urn:uuid:media-${p.id}-$k';
    mediaRefs.add({'comment': images[k].$2, 'link': {'reference': url}});
    add(url, {
      'resourceType': 'Media',
      'status': 'completed',
      'type': {'text': 'image'},
      'subject': {'reference': pat},
      'partOf': [{'reference': proc}],
      'createdDateTime': when,
      'note': [{'text': images[k].$2}],
      'content': {'contentType': 'image/jpeg', 'url': images[k].$1, 'title': images[k].$2},
    }, {'method': 'POST', 'url': 'Media'});
  }

  add(proc, {
    'resourceType': 'Procedure',
    'identifier': [{'system': 'urn:operai:endoscopy-id', 'value': p.id}],
    if (p.orderId.isNotEmpty) 'basedOn': [{'identifier': {'system': 'urn:operai:order', 'value': p.orderId}}],
    'status': 'completed',
    'code': code,
    'subject': {'reference': pat},
    'performedDateTime': when,
    'performer': [
      {'actor': {'display': p.endoscopist}},
      if (p.assistant.isNotEmpty) {'actor': {'display': p.assistant}, 'function': {'text': 'Assistant'}},
    ],
    'location': {'display': p.site},
    if (ind.isNotEmpty) 'reasonCode': [{'text': ind}],
    if (p.aes.isNotEmpty) 'complication': p.aes.map((a) => {'text': '${a.type} – AGREE ${a.label}'}).toList(),
    'report': [{'reference': rep}],
  }, {'method': 'POST', 'url': 'Procedure'});

  add(rep, {
    'resourceType': 'DiagnosticReport',
    'status': p.isFinal ? 'final' : 'preliminary',
    'category': [{'text': 'Endoscopy'}],
    'code': {'text': '${procTypes[p.type]!.name} report'},
    'subject': {'reference': pat},
    'effectiveDateTime': when,
    if (p.finalised != null) 'issued': DateTime.fromMillisecondsSinceEpoch(p.finalised!).toUtc().toIso8601String(),
    'performer': [{'display': p.endoscopist}],
    'result': obsRefs,
    'media': mediaRefs,
    if (fs(p, 'diagnosis').isNotEmpty) 'conclusion': fs(p, 'diagnosis'),
    'presentedForm': [{'contentType': 'application/pdf', 'url': pdf, 'title': 'Procedure report'}],
  }, {'method': 'POST', 'url': 'DiagnosticReport'});

  return {'resourceType': 'Bundle', 'type': 'transaction', 'timestamp': DateTime.now().toUtc().toIso8601String(), 'entry': entries};
}

/// Writes the procedure package to the OPERAI Clinic outbox. Written to a temp folder, then renamed,
/// so OPERAI Clinic never reads a half-written package. Returns the package folder.
String sendToClinic(Store store, Procedure p, String pdfAbs) {
  final name = '${p.date}_${p.uhid}_${p.id}'.replaceAll(RegExp(r'[^\w\-.]'), '_');
  final out = Directory(store.outbox)..createSync(recursive: true);
  final tmp = Directory(pth.join(out.path, '.$name.tmp'));
  if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  Directory(pth.join(tmp.path, 'images')).createSync(recursive: true);
  File(pdfAbs).copySync(pth.join(tmp.path, 'report.pdf'));
  final imgs = <(String, String)>[];
  var n = 0;
  for (final im in store.images(p.id).where((i) => i.inReport)) {
    final src = File(store.abs(im.file));
    if (!src.existsSync()) continue;
    final rel = 'images/${(++n).toString().padLeft(2, '0')}${pth.extension(im.file)}';
    src.copySync(pth.join(tmp.path, rel));
    imgs.add((rel, im.tag));
  }
  const enc = JsonEncoder.withIndent('  ');
  File(pth.join(tmp.path, 'result.json')).writeAsStringSync(enc.convert(resultJson(p, imgs.map((e) => e.$1).toList(), 'report.pdf')));
  File(pth.join(tmp.path, 'fhir.json')).writeAsStringSync(enc.convert(fhirBundle(p, imgs, 'report.pdf')));
  final dest = Directory(pth.join(out.path, name));
  if (dest.existsSync()) dest.deleteSync(recursive: true);
  tmp.renameSync(dest.path);
  p.exportedAt = DateTime.now().toIso8601String();
  return dest.path;
}
