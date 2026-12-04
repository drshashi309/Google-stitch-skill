import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'ai/cade_controller.dart';
import 'models.dart';
import 'operai_link.dart';
import 'report_pdf.dart';
import 'schema.dart';
import 'store.dart';

enum Screen { worklist, capture, report, followup, quality, settings }

class AppState extends ChangeNotifier {
  final Store store;
  Procedure? cur;
  List<ImageRec> imgs = [];
  Screen tab = Screen.worklist;
  List<ClinicOrder> orders = [];
  late final CadeController ai = CadeController(this);

  AppState(this.store) {
    refreshOrders();
    if (s.aiModel.isNotEmpty) unawaited(ai.load().then((ok) => ok && s.aiOn ? ai.setEnabled(true) : null));
  }

  AppSettings get s => store.settings;

  void go(Screen t) {
    tab = t;
    if (t == Screen.worklist) refreshOrders();
    notifyListeners();
  }

  void open(Procedure? p, [Screen? t]) {
    cur = p;
    imgs = p == null ? [] : store.images(p.id);
    if (t != null) tab = t;
    notifyListeners();
  }

  void changed([Procedure? p]) {
    final x = p ?? cur;
    if (x != null) store.save(x);
    notifyListeners();
  }

  Procedure create(Procedure p) {
    store.save(p);
    if (p.endoscopist.isNotEmpty && !s.endoscopists.contains(p.endoscopist)) {
      s.endoscopists.add(p.endoscopist);
      store.saveSettings();
    }
    return p;
  }

  void refreshOrders() {
    orders = readOrders(store);
    // hide orders that already became procedures
    final used = store.procs.map((p) => p.orderId).where((x) => x.isNotEmpty).toSet();
    orders = orders.where((o) => o.orderId.isEmpty || !used.contains(o.orderId)).toList();
  }

  Procedure startFromOrder(ClinicOrder o) {
    final p = create(procedureFromOrder(o, s));
    markOrderUsed(store, o);
    refreshOrders();
    return p;
  }

  void addImage(ImageRec im) {
    store.saveImage(im);
    imgs.add(im);
    derive();
  }

  void derive() {
    if (cur == null) return;
    deriveFromImages(cur!, imgs.map((i) => i.tag));
    changed();
  }

  void deleteImage(ImageRec im) {
    store.deleteImage(im);
    imgs.removeWhere((i) => i.id == im.id);
    derive();
  }

  ({List<Procedure> d24, List<Procedure> d30, List<Procedure> soon}) fuDue() {
    final t = today();
    final ps = store.procs;
    return (
      d24: ps.where((p) => !p.fu24.done && p.date.compareTo(t) <= 0 && p.date.compareTo(addDays(t, -7)) >= 0).toList(),
      d30: ps.where((p) => !p.fu30.done && daysSince(p.date) >= 30 && daysSince(p.date) <= 90).toList(),
      soon: ps.where((p) => !p.fu30.done && daysSince(p.date) >= 23 && daysSince(p.date) < 30).toList(),
    );
  }

  List<Field> missing(Procedure p) {
    final out = <Field>[];
    if (p.uhid.isEmpty) out.add(const Field('uhid', 'UHID', FT.text));
    if (p.age == null) out.add(const Field('age', 'Age', FT.num));
    if (p.endoscopist.isEmpty) out.add(const Field('endoscopist', 'Endoscopist', FT.text));
    for (final fd in [...commonFields, ...procFields[p.type]!]) {
      if (fd.req && fd.visible(p) && (p.f[fd.k] == null || '${p.f[fd.k]}'.isEmpty)) out.add(fd);
    }
    return out;
  }

  /// Finalise: lock status, write PDF, and (if enabled) send the package to OPERAI Clinic.
  Future<String> finalise(Procedure p) async {
    if (p.type == 'colon' && n0(p, 'polyps_removed') > 0 && !isN(p, 'adenomas') && fs(p, 'histology_pending').isEmpty) {
      p.f['histology_pending'] = 'yes';
    }
    p.status = 'final';
    p.finalised = DateTime.now().millisecondsSinceEpoch;
    final pdf = await saveReportPdf(store, p);
    var msg = 'Report finalised. PDF saved.';
    if (s.autoSendToClinic) {
      try {
        sendToClinic(store, p, pdf);
        msg = 'Report finalised and sent to OPERAI Clinic.';
      } catch (e) {
        msg = 'Report finalised. Could not write to the OPERAI Clinic folder: $e';
      }
    }
    changed(p);
    return msg;
  }
}

Future<void> openWithSystem(String path) async {
  if (Platform.isWindows) {
    await Process.run('cmd', ['/c', 'start', '', path]);
  } else if (Platform.isMacOS) {
    await Process.run('open', [path]);
  } else {
    await Process.run('xdg-open', [path]);
  }
}
