// Data model. A procedure is stored as JSON in SQLite; images and videos are ordinary files on disk.
import 'dart:convert';
import 'dart:math';

String uid(String prefix) {
  final r = Random();
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36).toUpperCase();
  final s = List.generate(4, (_) => '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'[r.nextInt(36)]).join();
  return '$prefix$t$s';
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String today() => isoDate(DateTime.now());
String nowTime() {
  final d = DateTime.now();
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

DateTime? parseIso(String? s) => (s == null || s.isEmpty) ? null : DateTime.tryParse(s);
String addDays(String iso, int n) => isoDate(DateTime.parse(iso).add(Duration(days: n)));
String addMonths(String iso, int n) {
  final d = DateTime.parse(iso);
  return isoDate(DateTime(d.year, d.month + n, min(d.day, 28)));
}

int daysSince(String? iso) {
  final d = parseIso(iso);
  if (d == null) return 0;
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
}

class AdverseEvent {
  String id, type, timing, date, asge, agree, econ, notes;
  num? cost;
  int days, icu;
  AdverseEvent({
    String? id, required this.type, this.timing = 'intra', String? date, this.asge = '', required this.agree,
    this.econ = '', this.notes = '', this.cost, this.days = 0, this.icu = 0,
  })  : id = id ?? uid('A'),
        date = date ?? today();
  String get label => econ.isEmpty ? agree : '$agree-$econ';
  Map<String, dynamic> toJson() => {
        'id': id, 'type': type, 'timing': timing, 'date': date, 'asge': asge, 'agree': agree, 'econ': econ,
        'notes': notes, 'cost': cost, 'days': days, 'icu': icu,
      };
  factory AdverseEvent.fromJson(Map<String, dynamic> j) => AdverseEvent(
        id: j['id'], type: j['type'] ?? '', timing: j['timing'] ?? '', date: j['date'], asge: j['asge'] ?? '',
        agree: j['agree'] ?? 'I', econ: j['econ'] ?? '', notes: j['notes'] ?? '', cost: j['cost'],
        days: (j['days'] ?? 0) as int, icu: (j['icu'] ?? 0) as int,
      );
}

class FollowUp {
  String status, date, notes; // status: '', ok, ae, unreachable
  FollowUp({this.status = '', this.date = '', this.notes = ''});
  bool get done => status.isNotEmpty;
  Map<String, dynamic> toJson() => {'status': status, 'date': date, 'notes': notes};
  factory FollowUp.fromJson(Map<String, dynamic>? j) =>
      j == null ? FollowUp() : FollowUp(status: j['status'] ?? '', date: j['date'] ?? '', notes: j['notes'] ?? '');
}

class VideoRec {
  String file; // path relative to the data folder
  int bytes, secs;
  String at;
  VideoRec({required this.file, required this.bytes, required this.secs, required this.at});
  Map<String, dynamic> toJson() => {'file': file, 'bytes': bytes, 'secs': secs, 'at': at};
  factory VideoRec.fromJson(Map<String, dynamic> j) =>
      VideoRec(file: j['file'], bytes: j['bytes'] ?? 0, secs: j['secs'] ?? 0, at: j['at'] ?? '');
}

class Procedure {
  String id, type, site, endoscopist, assistant, date, time, uhid, name, sex, phone, referrer, status;
  num? age;
  String orderId; // OPERAI Clinic order this procedure came from, if any
  Map<String, dynamic> f; // procedure-specific fields
  Map<String, int> timers; // epoch ms
  List<AdverseEvent> aes;
  FollowUp fu24, fu30;
  List<VideoRec> videos;
  int created, updated;
  int? finalised;
  String exportedAt; // last time sent to OPERAI Clinic outbox
  Map<String, dynamic> ai; // AI polyp detection log: model, activeSecs, alerts, alertsWithdrawal, events (see ai/cade_controller.dart)

  Procedure({
    String? id, required this.type, this.site = '', this.endoscopist = '', this.assistant = '', String? date,
    String? time, this.uhid = '', this.name = '', this.age, this.sex = '', this.phone = '', this.referrer = '',
    this.status = 'draft', this.orderId = '', Map<String, dynamic>? f, Map<String, int>? timers,
    List<AdverseEvent>? aes, FollowUp? fu24, FollowUp? fu30, List<VideoRec>? videos, int? created, int? updated,
    this.finalised, this.exportedAt = '', Map<String, dynamic>? ai,
  })  : id = id ?? uid('P'),
        date = date ?? today(),
        time = time ?? nowTime(),
        f = f ?? {},
        timers = timers ?? {},
        aes = aes ?? [],
        fu24 = fu24 ?? FollowUp(),
        fu30 = fu30 ?? FollowUp(),
        videos = videos ?? [],
        ai = ai ?? {},
        created = created ?? DateTime.now().millisecondsSinceEpoch,
        updated = updated ?? DateTime.now().millisecondsSinceEpoch;

  bool get isFinal => status == 'final';

  Map<String, dynamic> toJson() => {
        'id': id, 'type': type, 'site': site, 'endoscopist': endoscopist, 'assistant': assistant, 'date': date,
        'time': time, 'uhid': uhid, 'name': name, 'age': age, 'sex': sex, 'phone': phone, 'referrer': referrer,
        'status': status, 'orderId': orderId, 'f': f, 'timers': timers, 'aes': aes.map((a) => a.toJson()).toList(),
        'fu24': fu24.toJson(), 'fu30': fu30.toJson(), 'videos': videos.map((v) => v.toJson()).toList(),
        'created': created, 'updated': updated, 'finalised': finalised, 'exportedAt': exportedAt,
        if (ai.isNotEmpty) 'ai': ai,
      };

  factory Procedure.fromJson(Map<String, dynamic> j) => Procedure(
        id: j['id'], type: j['type'], site: j['site'] ?? '', endoscopist: j['endoscopist'] ?? '',
        assistant: j['assistant'] ?? '', date: j['date'], time: j['time'] ?? '', uhid: j['uhid'] ?? '',
        name: j['name'] ?? '', age: j['age'], sex: j['sex'] ?? '', phone: j['phone'] ?? '',
        referrer: j['referrer'] ?? '', status: j['status'] ?? 'draft', orderId: j['orderId'] ?? '',
        f: Map<String, dynamic>.from(j['f'] ?? {}),
        timers: Map<String, int>.from((j['timers'] ?? {}).map((k, v) => MapEntry(k as String, (v as num).toInt()))),
        aes: ((j['aes'] ?? []) as List).map((a) => AdverseEvent.fromJson(Map<String, dynamic>.from(a))).toList(),
        fu24: FollowUp.fromJson(j['fu24'] == null ? null : Map<String, dynamic>.from(j['fu24'])),
        fu30: FollowUp.fromJson(j['fu30'] == null ? null : Map<String, dynamic>.from(j['fu30'])),
        videos: ((j['videos'] ?? []) as List).map((v) => VideoRec.fromJson(Map<String, dynamic>.from(v))).toList(),
        created: j['created'], updated: j['updated'], finalised: j['finalised'], exportedAt: j['exportedAt'] ?? '',
        ai: j['ai'] is Map ? Map<String, dynamic>.from(j['ai']) : null,
      );

  /// One line for the report when the AI was used, else ''.
  String get aiSummary {
    final secs = (ai['activeSecs'] as num?) ?? 0;
    if (secs <= 0) return '';
    final n = ai['alerts'] ?? 0, nw = ai['alertsWithdrawal'] ?? 0;
    return 'AI-assisted polyp detection (CADe) was used for ${(secs / 60).toStringAsFixed(1)} min: $n AI alert${n == 1 ? '' : 's'}'
        '${type == 'colon' ? ' ($nw during withdrawal)' : ''}. Model: ${ai['model'] ?? 'unknown'}.';
  }

  String encode() => jsonEncode(toJson());
}

class ImageRec {
  String id, procId, file, tag; // file is relative to the data folder
  int ts, w, h;
  bool inReport;
  ImageRec({String? id, required this.procId, required this.file, required this.tag, int? ts, this.w = 0, this.h = 0, this.inReport = true})
      : id = id ?? uid('I'),
        ts = ts ?? DateTime.now().millisecondsSinceEpoch;
}

/// A procedure order sent by OPERAI Clinic (inbox/*.json). See INTEGRATION.md.
class ClinicOrder {
  String orderId, type, uhid, name, sex, phone, referrer, site, endoscopist, date, notes, file;
  num? age;
  ClinicOrder({
    required this.orderId, required this.type, required this.uhid, this.name = '', this.sex = '', this.phone = '',
    this.referrer = '', this.site = '', this.endoscopist = '', this.date = '', this.notes = '', this.age, this.file = '',
  });
  factory ClinicOrder.fromJson(Map<String, dynamic> j, String file) => ClinicOrder(
        orderId: '${j['orderId'] ?? ''}', type: '${j['procedure'] ?? j['type'] ?? 'colon'}', uhid: '${j['uhid'] ?? ''}',
        name: '${j['name'] ?? ''}', sex: '${j['sex'] ?? ''}', phone: '${j['phone'] ?? ''}',
        referrer: '${j['referrer'] ?? ''}', site: '${j['site'] ?? ''}', endoscopist: '${j['endoscopist'] ?? ''}',
        date: '${j['date'] ?? ''}', notes: '${j['notes'] ?? ''}', age: j['age'] is num ? j['age'] : num.tryParse('${j['age'] ?? ''}'), file: file,
      );
}
