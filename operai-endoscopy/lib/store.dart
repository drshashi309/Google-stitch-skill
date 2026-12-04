// Local storage: one data folder holding endoscopy.db (SQLite), images/, videos/, reports/, exports/ and operai/.
// Nothing is uploaded anywhere. Back up by copying the data folder.
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'models.dart';
import 'schema.dart';

class AppSettings {
  String hospital = '', address = '', phone = '', logoFile = '';
  List<String> sites = ['Centre 1', 'Centre 2'];
  List<String> endoscopists = [];
  String resolution = '1080p'; // 720p | 1080p | 4k | max
  int fps = 30, videoMbps = 12;
  String captureKey = 'F8', recordKey = 'F9', cameraName = '';
  int adrMinAge = 45, minN = 75, adrMinN = 100, reportImages = 6;
  String adrScope = 'all';
  num baselineCost = 3000;
  String currency = '₹';
  Map<String, Map<String, List<num?>>> targets = {};
  String operaiInbox = '', operaiOutbox = ''; // empty = <data>/operai/inbox and outbox
  bool autoSendToClinic = true;
  // AI polyp detection (CADe)
  String aiModel = ''; // path relative to the data folder (models/...) or absolute
  double aiConf = 0.35;
  int aiMinHits = 2, aiMaxFps = 10, aiImgsz = 640;
  bool aiOn = false, aiBeep = false, aiSnapshot = false, aiShowConf = false;
  String aiKey = 'F7';

  QSettings get q => QSettings(adrMinAge: adrMinAge, adrScope: adrScope, minN: minN, adrMinN: adrMinN);

  (num?, num?) target(String type, QI qi) {
    final o = targets[type]?[qi.k];
    return o == null ? qi.t : (o[0], o.length > 1 ? o[1] : o[0]);
  }

  Map<String, dynamic> toJson() => {
        'hospital': hospital, 'address': address, 'phone': phone, 'logoFile': logoFile, 'sites': sites,
        'endoscopists': endoscopists, 'resolution': resolution, 'fps': fps, 'videoMbps': videoMbps,
        'captureKey': captureKey, 'recordKey': recordKey, 'cameraName': cameraName, 'adrMinAge': adrMinAge,
        'minN': minN, 'adrMinN': adrMinN, 'reportImages': reportImages, 'adrScope': adrScope,
        'baselineCost': baselineCost, 'currency': currency, 'targets': targets, 'operaiInbox': operaiInbox,
        'operaiOutbox': operaiOutbox, 'autoSendToClinic': autoSendToClinic,
        'aiModel': aiModel, 'aiConf': aiConf, 'aiMinHits': aiMinHits, 'aiMaxFps': aiMaxFps, 'aiImgsz': aiImgsz,
        'aiOn': aiOn, 'aiBeep': aiBeep, 'aiSnapshot': aiSnapshot, 'aiShowConf': aiShowConf, 'aiKey': aiKey,
      };

  static AppSettings fromJson(Map<String, dynamic> j) {
    final s = AppSettings();
    T g<T>(String k, T d) => j[k] is T ? j[k] as T : d;
    s.hospital = g('hospital', s.hospital);
    s.address = g('address', s.address);
    s.phone = g('phone', s.phone);
    s.logoFile = g('logoFile', s.logoFile);
    s.sites = List<String>.from(j['sites'] ?? s.sites);
    s.endoscopists = List<String>.from(j['endoscopists'] ?? s.endoscopists);
    s.resolution = g('resolution', s.resolution);
    s.fps = g('fps', s.fps);
    s.videoMbps = g('videoMbps', s.videoMbps);
    s.captureKey = g('captureKey', s.captureKey);
    s.recordKey = g('recordKey', s.recordKey);
    s.cameraName = g('cameraName', s.cameraName);
    s.adrMinAge = g('adrMinAge', s.adrMinAge);
    s.minN = g('minN', s.minN);
    s.adrMinN = g('adrMinN', s.adrMinN);
    s.reportImages = g('reportImages', s.reportImages);
    s.adrScope = g('adrScope', s.adrScope);
    s.baselineCost = g<num>('baselineCost', s.baselineCost);
    s.currency = g('currency', s.currency);
    s.operaiInbox = g('operaiInbox', s.operaiInbox);
    s.operaiOutbox = g('operaiOutbox', s.operaiOutbox);
    s.autoSendToClinic = g('autoSendToClinic', s.autoSendToClinic);
    s.aiModel = g('aiModel', s.aiModel);
    s.aiConf = g<num>('aiConf', s.aiConf).toDouble();
    s.aiMinHits = g('aiMinHits', s.aiMinHits);
    s.aiMaxFps = g('aiMaxFps', s.aiMaxFps);
    s.aiImgsz = g('aiImgsz', s.aiImgsz);
    s.aiOn = g('aiOn', s.aiOn);
    s.aiBeep = g('aiBeep', s.aiBeep);
    s.aiSnapshot = g('aiSnapshot', s.aiSnapshot);
    s.aiShowConf = g('aiShowConf', s.aiShowConf);
    s.aiKey = g('aiKey', s.aiKey);
    final t = j['targets'];
    if (t is Map) {
      s.targets = t.map((type, m) => MapEntry('$type', (m as Map).map((k, v) => MapEntry('$k', List<num?>.from(v)))));
    }
    return s;
  }
}

class Store {
  late final String dir;
  late final Database _db;
  late AppSettings settings;
  final List<Procedure> procs = [];

  String get dbPath => pth.join(dir, 'endoscopy.db');
  String abs(String rel) => pth.join(dir, rel);
  String get inbox => settings.operaiInbox.isNotEmpty ? settings.operaiInbox : pth.join(dir, 'operai', 'inbox');
  String get outbox => settings.operaiOutbox.isNotEmpty ? settings.operaiOutbox : pth.join(dir, 'operai', 'outbox');

  /// Opens (or creates) the data folder. [dataDir] overrides the saved location (command line --data=).
  static Future<Store> open({String? dataDir}) async {
    final s = Store();
    String d;
    if (dataDir != null && dataDir.isNotEmpty) {
      d = dataDir;
    } else {
      final loc = File(pth.join((await getApplicationSupportDirectory()).path, 'location.json'));
      if (loc.existsSync()) {
        d = jsonDecode(loc.readAsStringSync())['dataDir'];
      } else {
        // Older installs kept their data in "OPERAI Endoscopy": keep using that folder if it exists.
        final docs = (await getApplicationDocumentsDirectory()).path, old = pth.join(docs, 'OPERAI Endoscopy');
        d = Directory(old).existsSync() ? old : pth.join(docs, 'EndoQI');
      }
    }
    s.dir = d;
    for (final sub in ['images', 'videos', 'reports', 'exports', 'backups', 'operai/inbox', 'operai/inbox/done', 'operai/outbox']) {
      Directory(pth.join(d, sub)).createSync(recursive: true);
    }
    s._db = sqlite3.open(s.dbPath);
    s._db.execute('''
      PRAGMA journal_mode=WAL;
      CREATE TABLE IF NOT EXISTS procedures(id TEXT PRIMARY KEY, type TEXT, date TEXT, uhid TEXT, status TEXT, json TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS images(id TEXT PRIMARY KEY, proc_id TEXT NOT NULL, file TEXT, tag TEXT, ts INTEGER, w INTEGER, h INTEGER, in_report INTEGER);
      CREATE INDEX IF NOT EXISTS images_proc ON images(proc_id);
      CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v TEXT);
    ''');
    final sf = File(pth.join(d, 'settings.json'));
    s.settings = sf.existsSync() ? AppSettings.fromJson(jsonDecode(sf.readAsStringSync())) : AppSettings();
    s.procs
      ..clear()
      ..addAll(s._db.select('SELECT json FROM procedures').map((r) => Procedure.fromJson(jsonDecode(r['json'] as String))));
    return s;
  }

  /// Remember a different data folder for next start.
  static Future<void> setLocation(String newDir) async {
    final loc = File(pth.join((await getApplicationSupportDirectory()).path, 'location.json'));
    loc.parent.createSync(recursive: true);
    loc.writeAsStringSync(jsonEncode({'dataDir': newDir}));
  }

  void saveSettings() =>
      File(pth.join(dir, 'settings.json')).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(settings.toJson()));

  void save(Procedure p) {
    p.updated = DateTime.now().millisecondsSinceEpoch;
    _db.execute('INSERT OR REPLACE INTO procedures(id,type,date,uhid,status,json) VALUES(?,?,?,?,?,?)',
        [p.id, p.type, p.date, p.uhid, p.status, p.encode()]);
    if (!procs.contains(p)) {
      procs.removeWhere((x) => x.id == p.id);
      procs.add(p);
    }
  }

  void saveAll(Iterable<Procedure> ps) {
    _db.execute('BEGIN');
    for (final p in ps) {
      save(p);
    }
    _db.execute('COMMIT');
  }

  void delete(Procedure p) {
    for (final im in images(p.id)) {
      deleteImage(im);
    }
    _db.execute('DELETE FROM procedures WHERE id=?', [p.id]);
    procs.removeWhere((x) => x.id == p.id);
  }

  Procedure? byId(String id) {
    for (final p in procs) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<ImageRec> images(String procId) => _db
      .select('SELECT * FROM images WHERE proc_id=? ORDER BY ts', [procId])
      .map((r) => ImageRec(
          id: r['id'], procId: r['proc_id'], file: r['file'], tag: r['tag'] ?? '', ts: r['ts'], w: r['w'] ?? 0, h: r['h'] ?? 0,
          inReport: (r['in_report'] ?? 1) == 1))
      .toList();

  void saveImage(ImageRec im) => _db.execute(
      'INSERT OR REPLACE INTO images(id,proc_id,file,tag,ts,w,h,in_report) VALUES(?,?,?,?,?,?,?,?)',
      [im.id, im.procId, im.file, im.tag, im.ts, im.w, im.h, im.inReport ? 1 : 0]);

  void deleteImage(ImageRec im) {
    final f = File(abs(im.file));
    if (f.existsSync()) f.deleteSync();
    _db.execute('DELETE FROM images WHERE id=?', [im.id]);
  }

  /// Folder for one procedure's media: images/2026/2026-12-04_UH123_P.../
  String mediaFolder(Procedure p, String kind) {
    final safe = '${p.date}_${p.uhid}_${p.id}'.replaceAll(RegExp(r'[^\w\-.]'), '_');
    final rel = pth.join(kind, p.date.substring(0, 4), safe);
    Directory(abs(rel)).createSync(recursive: true);
    return rel;
  }

  /// Copy a captured file into the data folder; returns its path relative to the data folder.
  String importFile(Procedure p, String kind, String src, String name) {
    final rel = pth.join(mediaFolder(p, kind), name);
    final f = File(src);
    try {
      f.renameSync(abs(rel));
    } catch (_) {
      f.copySync(abs(rel));
      try {
        f.deleteSync();
      } catch (_) {}
    }
    return rel;
  }

  /// Consistent snapshot of the database into backups/ (images and videos are already plain files).
  String backupDb() {
    final name = 'endoscopy_${DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-')}.db';
    final out = pth.join(dir, 'backups', name);
    _db.execute('VACUUM INTO ?', [out]);
    return out;
  }

  void close() => _db.close();
}
