// End-to-end workflow without the camera: order in → procedure → images → finalise → OPERAI Clinic package out.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:operai_endoscopy/app_state.dart';
import 'package:operai_endoscopy/exports.dart';
import 'package:operai_endoscopy/models.dart';
import 'package:operai_endoscopy/operai_link.dart';
import 'package:operai_endoscopy/qi.dart';
import 'package:operai_endoscopy/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('endo_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('order → capture → finalise → FHIR package for OPERAI Clinic', () async {
    final store = await Store.open(dataDir: tmp.path);
    store.settings.sites = ['Main'];
    // OPERAI Clinic drops an order
    File('${store.inbox}/ORD-77.json').writeAsStringSync(jsonEncode({
      'orderId': 'ORD-77', 'procedure': 'colon', 'uhid': 'OP-000231', 'name': 'Test Patient', 'age': 58, 'sex': 'M', 'referrer': 'Dr R',
    }));
    final app = AppState(store);
    expect(app.orders.single.uhid, 'OP-000231');
    final p = app.startFromOrder(app.orders.single);
    expect(app.orders, isEmpty);
    expect(File('${store.inbox}/done/ORD-77.json').existsSync(), isTrue);
    app.open(p);

    // two "captured" images (any JPEG bytes will do for the package test)
    final jpg = base64Decode('/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=');
    for (final tag in ['Ileocaecal valve', 'Appendiceal orifice']) {
      final src = File('${tmp.path}/x.jpg')..writeAsBytesSync(jpg);
      final rel = store.importFile(p, 'images', src.path, '${tag.replaceAll(' ', '_')}.jpg');
      app.addImage(ImageRec(procId: p.id, file: rel, tag: tag));
    }
    expect(p.f['cecum_photo'], 'yes');

    p.f.addAll({
      'indication': 'screening', 'consent': 'yes', 'bbps_right': 2, 'bbps_transverse': 3, 'bbps_left': 3, 'cecum_reached': 'yes',
      'withdrawal_min': 9.5, 'polyps_removed': 1, 'polyps_retrieved': 1, 'adenomas': 1, 'diagnosis': 'Tubular adenoma, 6 mm, removed',
    });
    p.endoscopist = 'Dr S';
    expect(app.missing(p), isEmpty);
    final msg = await app.finalise(p);
    expect(msg, contains('sent to OPERAI Clinic'));

    final pkgs = Directory(store.outbox).listSync().whereType<Directory>().toList();
    expect(pkgs, hasLength(1));
    final pkg = pkgs.single.path;
    expect(File('$pkg/report.pdf').lengthSync(), greaterThan(1000));
    expect(File('$pkg/images/01.jpg').existsSync(), isTrue);
    final result = jsonDecode(File('$pkg/result.json').readAsStringSync());
    expect(result['uhid'], 'OP-000231');
    expect(result['orderId'], 'ORD-77');
    final fhir = jsonDecode(File('$pkg/fhir.json').readAsStringSync());
    expect(fhir['resourceType'], 'Bundle');
    final types = (fhir['entry'] as List).map((e) => e['resource']['resourceType']).toSet();
    expect(types, containsAll(['Patient', 'Procedure', 'DiagnosticReport', 'Observation', 'Media']));
    final patient = (fhir['entry'] as List).firstWhere((e) => e['resource']['resourceType'] == 'Patient');
    expect(patient['request']['url'], 'Patient?identifier=urn:operai:uhid|OP-000231');
    final rep = (fhir['entry'] as List).firstWhere((e) => e['resource']['resourceType'] == 'DiagnosticReport')['resource'];
    expect(rep['status'], 'final');
    expect(rep['conclusion'], 'Tubular adenoma, 6 mm, removed');

    // persisted across restart
    store.close();
    final again = await Store.open(dataDir: tmp.path);
    expect(again.procs.single.isFinal, isTrue);
    expect(again.images(p.id), hasLength(2));
    expect(File(again.backupDb()).existsSync(), isTrue);
    again.close();
  });

  test('demo data produces sensible quality figures and CSV exports', () async {
    final store = await Store.open(dataDir: tmp.path);
    store.saveAll(demoData(store.settings));
    final colon = store.procs.where((p) => p.type == 'colon').toList();
    final r = computeQI('colon', colon, colon, store.settings.q);
    expect(r['adr']!.v!, inInclusiveRange(0.2, 0.5));
    expect(r['cir']!.v!, greaterThan(0.85));
    for (final path in [exportType(store, 'ercp', store.procs.where((p) => p.type == 'ercp').toList()), exportQA(store), exportAE(store)]) {
      final text = File(path).readAsStringSync();
      expect(text.split('\r\n').length, greaterThan(1));
      expect(text, isNot(contains('Test Patient')));
    }
    store.close();
  });

  test('launch arguments from OPERAI Clinic', () {
    final o = orderFromArgs(parseArgs(['--uhid=OP-9', '--name=A B', '--age=60', '--sex=F', '--type=ercp', '--order=X1']))!;
    expect((o.uhid, o.type, o.age, o.orderId), ('OP-9', 'ercp', 60, 'X1'));
  });
}
