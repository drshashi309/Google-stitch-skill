// CSV exports (UHID only, no patient names) and demo data.
import 'dart:io';
import 'dart:math';
import 'package:path/path.dart' as pth;
import 'models.dart';
import 'schema.dart';
import 'store.dart';

String csv(List<Map<String, dynamic>> rows, List<String> cols) {
  String q(dynamic v) {
    final s = v == null ? '' : '$v';
    return RegExp(r'[",\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return [cols.join(','), ...rows.map((r) => cols.map((c) => q(r[c])).join(','))].join('\r\n');
}

String _write(Store s, String name, String data) {
  final f = File(pth.join(s.dir, 'exports', name));
  f.writeAsStringSync('﻿$data'); // BOM so Excel opens UTF-8 correctly
  return f.path;
}

String exportType(Store s, String type, List<Procedure> rows) {
  final keys = [...procFields[type]!.map((f) => f.k), ...commonFields.map((f) => f.k), 'comfort', 'satisfaction'];
  final data = rows.map((p) {
    final r = <String, dynamic>{
      'id': p.id, 'date': p.date, 'site': p.site, 'endoscopist': p.endoscopist, 'uhid': p.uhid, 'age': p.age, 'sex': p.sex, 'status': p.status,
    };
    for (final k in keys) {
      r[k] = p.f[k];
    }
    r['adverse_events'] = p.aes.map((a) => '${a.type} ${a.label}').join('; ');
    r['fu24'] = p.fu24.status;
    r['fu30'] = p.fu30.status;
    final aiSecs = (p.ai['activeSecs'] as num?) ?? 0;
    r['ai_minutes'] = aiSecs > 0 ? (aiSecs / 60).toStringAsFixed(1) : '';
    r['ai_alerts'] = aiSecs > 0 ? p.ai['alerts'] : '';
    r['ai_alerts_withdrawal'] = aiSecs > 0 ? p.ai['alertsWithdrawal'] : '';
    r['ai_model'] = p.ai['model'] ?? '';
    return r;
  }).toList();
  return _write(s, 'endoscopy_${type}_${today()}.csv',
      csv(data, ['id', 'date', 'site', 'endoscopist', 'uhid', 'age', 'sex', 'status', ...keys, 'adverse_events', 'fu24', 'fu30', 'ai_minutes', 'ai_alerts', 'ai_alerts_withdrawal', 'ai_model']));
}

/// Same columns as the colonoscopy-qa toolkit template.
String exportQA(Store s) {
  final rows = s.procs.where((p) => p.type == 'colon').map((p) => <String, dynamic>{
        'id': p.id, 'date': p.date, 'endoscopist': p.endoscopist, 'patient_id': p.uhid, 'age': p.age, 'sex': p.sex,
        'indication': p.f['indication'], 'cade': p.f['cade'], 'cecum_reached': p.f['cecum_reached'], 'cecum_photo': p.f['cecum_photo'],
        'bbps_right': p.f['bbps_right'], 'bbps_transverse': p.f['bbps_transverse'], 'bbps_left': p.f['bbps_left'], 'bbps_total': '',
        'withdrawal_min': p.f['withdrawal_min'], 'polyps_detected': p.f['polyps_detected'], 'polyps_removed': p.f['polyps_removed'],
        'polyps_retrieved': p.f['polyps_retrieved'], 'histology_pending': p.f['histology_pending'], 'adenomas': p.f['adenomas'],
        'ssl': p.f['ssl'], 'advanced_adenoma': p.f['advanced_adenoma'], 'cancer': p.f['cancer'],
        'perforation': hasAE(p, RegExp('Perforation')) ? 'yes' : (p.fu30.done ? 'no' : ''),
        'bleeding': hasAE(p, RegExp('Bleeding'), 'II') ? 'yes' : (n0(p, 'polyps_removed') > 0 && p.fu30.done ? 'no' : ''),
        'discomfort': p.f['comfort'], 'notes': p.site,
      });
  const cols = ['id', 'date', 'endoscopist', 'patient_id', 'age', 'sex', 'indication', 'cade', 'cecum_reached', 'cecum_photo', 'bbps_right', 'bbps_transverse', 'bbps_left', 'bbps_total', 'withdrawal_min', 'polyps_detected', 'polyps_removed', 'polyps_retrieved', 'histology_pending', 'adenomas', 'ssl', 'advanced_adenoma', 'cancer', 'perforation', 'bleeding', 'discomfort', 'notes'];
  return _write(s, 'colonoscopy_for_qa_toolkit_${today()}.csv', csv(rows.toList(), cols));
}

String exportAE(Store s) {
  final rows = <Map<String, dynamic>>[];
  for (final p in s.procs) {
    for (final a in p.aes) {
      rows.add({
        'procedure_id': p.id, 'proc_date': p.date, 'type': procTypes[p.type]!.short, 'site': p.site, 'endoscopist': p.endoscopist,
        'uhid': p.uhid, 'age': p.age, 'asa': p.f['asa'], 'sedation': p.f['sedation'], 'antithrombotics': p.f['anticoag'],
        'event': a.type, 'timing': a.timing, 'detected': a.date, 'asge': a.asge, 'agree': a.agree, 'aig_economic': a.econ,
        'aig_agree': a.label, 'cost': a.cost, 'hospital_days': a.days, 'icu_days': a.icu, 'management': a.notes,
      });
    }
  }
  const cols = ['procedure_id', 'proc_date', 'type', 'site', 'endoscopist', 'uhid', 'age', 'asa', 'sedation', 'antithrombotics', 'event', 'timing', 'detected', 'asge', 'agree', 'aig_economic', 'aig_agree', 'cost', 'hospital_days', 'icu_days', 'management'];
  return _write(s, 'adverse_event_register_${today()}.csv', csv(rows, cols));
}

/// Synthetic demonstration data (fake UHIDs, no names).
List<Procedure> demoData(AppSettings st, {int seed = 7}) {
  final r = Random(seed);
  final endos = ['Dr A', 'Dr B', 'Dr C'];
  final sites = st.sites.isEmpty ? ['Centre 1'] : st.sites;
  bool c(double p) => r.nextDouble() < p;
  T pick<T>(List<T> l) => l[r.nextInt(l.length)];
  final out = <Procedure>[];
  final start = DateTime.now().subtract(const Duration(days: 420));
  void mk(String type, int n, void Function(Procedure p, double skill) fill) {
    for (var i = 0; i < n; i++) {
      final e = r.nextInt(endos.length);
      final skill = [1.0, 0.8, 0.6][e];
      final d = start.add(Duration(days: r.nextInt(420)));
      final p = Procedure(
        type: type, endoscopist: endos[e], site: pick(sites), date: isoDate(d), time: '${9 + r.nextInt(8)}:${pick(['00', '15', '30', '45'])}',
        uhid: 'DEMO-${(10000 + out.length).toString()}', age: 25 + r.nextInt(55), sex: pick(['M', 'F']), status: 'final',
      );
      p.f.addAll({'consent': c(0.99) ? 'yes' : 'no', 'asa': pick(['I', 'II', 'II', 'III']), 'sedation': pick(['conscious', 'propofol', 'topical']), 'comfort': '${1 + r.nextInt(c(0.9) ? 3 : 5)}'});
      fill(p, skill);
      final ds = daysSince(p.date);
      if (ds >= 1) p.fu24 = FollowUp(status: 'ok', date: addDays(p.date, 1));
      if (ds >= 30 && c(0.9)) p.fu30 = FollowUp(status: c(0.95) ? 'ok' : 'unreachable', date: addDays(p.date, 30));
      p.finalised = d.millisecondsSinceEpoch;
      out.add(p);
    }
  }

  mk('colon', 260, (p, s) {
    final ind = pick(['screening', 'screening', 'diagnostic', 'diagnostic', 'surveillance', 'fit_positive', 'therapeutic']);
    final reached = c(0.9 + 0.08 * s) ? 'yes' : 'no';
    final adenomas = c(0.22 + 0.2 * s) ? 1 + r.nextInt(3) : 0;
    final removed = adenomas + (c(0.2) ? 1 : 0);
    p.f.addAll({
      'indication': ind, 'cade': c(0.3) ? 'yes' : 'no', 'bbps_right': c(0.92) ? 2 + r.nextInt(2) : 1, 'bbps_transverse': c(0.95) ? 2 + r.nextInt(2) : 1,
      'bbps_left': c(0.95) ? 2 + r.nextInt(2) : 1, 'cecum_reached': reached, 'cecum_photo': reached == 'yes' && c(0.9) ? 'yes' : 'no',
      'withdrawal_min': double.parse((5.5 + 4 * s + r.nextDouble() * 3).toStringAsFixed(1)), 'polyps_detected': removed, 'polyps_removed': removed,
      if (removed > 0) ...{'polyps_retrieved': c(0.95) ? removed : removed - 1, 'polyps_3_9': removed, 'cold_snare_3_9': c(0.85) ? removed : 0, 'adenomas': adenomas, 'ssl': c(0.08 * s + 0.02) ? 1 : 0, 'histology_pending': 'no'},
    });
    if (c(0.004)) p.aes.add(AdverseEvent(type: 'Perforation', timing: 'intra', agree: 'IIIb', cost: 90000, econ: aigSuffix(90000, st.baselineCost), date: p.date));
    if (removed > 0 && c(0.02)) p.aes.add(AdverseEvent(type: 'Bleeding', timing: '24h', agree: 'IIIa', cost: 12000, econ: aigSuffix(12000, st.baselineCost), date: p.date));
  });
  mk('egd', 160, (p, s) {
    final ind = pick(['dyspepsia', 'gerd', 'dysphagia', 'anaemia', 'coeliac', 'ugib', 'barrett_surv']);
    final barrett = ind == 'barrett_surv' || c(0.04);
    p.f.addAll({
      'indication': ind, 'first_diagnostic': c(0.8) ? 'yes' : 'no', 'inspection_min': double.parse((5 + 4 * s + r.nextDouble() * 2).toStringAsFixed(1)),
      'landmarks_n': c(0.6 + 0.3 * s) ? 8 + r.nextInt(4) : 4 + r.nextInt(4), 'completed': c(0.98) ? 'yes' : 'no',
      'barrett': barrett ? 'yes' : 'no', if (barrett) ...{'prague_c': c(0.85) ? 2 : null, 'prague_m': 4, 'seattle': c(0.7 + 0.2 * s) ? 'yes' : 'no'},
      'duo_biopsies': ind == 'coeliac' ? (c(0.8) ? 4 : 2) : 0,
    });
  });
  mk('ercp', 90, (p, s) {
    final native = c(0.7);
    final stones = c(0.55);
    p.f.addAll({
      'indication': stones ? 'cbd_stone' : pick(['mal_dist', 'benign_stricture', 'stent_exchange', 'cholangitis']), 'indication_ok': c(0.99) ? 'yes' : 'no',
      'native_papilla': native ? 'yes' : 'no', 'normal_anatomy': 'yes', 'deep_cannulation': c(0.86 + 0.1 * s) ? 'yes' : 'no',
      'cannulation_min': double.parse((2 + r.nextDouble() * 8).toStringAsFixed(1)), if (native) 'nsaid': c(0.8 + 0.15 * s) ? 'yes' : 'no',
      'stones': stones ? 'yes' : 'no', if (stones) 'stone_clearance': c(0.82 + 0.12 * s) ? 'yes' : 'no', 'radiation_documented': c(0.95) ? 'yes' : 'no',
      'sphincterotomy': native && c(0.8) ? 'yes' : 'no', 'antibiotic_indicated': c(0.3) ? 'yes' : 'no',
    });
    if (p.f['antibiotic_indicated'] == 'yes') p.f['antibiotic_given'] = c(0.95) ? 'yes' : 'no';
    if (native && c(0.06)) p.aes.add(AdverseEvent(type: 'Post-ERCP pancreatitis', timing: '24h', agree: pick(['II', 'II', 'IIIa', 'IVa']), cost: 15000, econ: aigSuffix(15000, st.baselineCost), date: p.date));
    if (p.fu30.done) {
      p.f['fu_hospital_visit'] = c(0.1) ? 'yes' : 'no';
      p.f['fu_biliary_intervention'] = c(0.06) ? 'yes' : 'no';
    }
  });
  mk('eus', 70, (p, s) {
    final ind = pick(['panc_solid', 'panc_cyst', 'staging_rectal', 'sel', 'cbd_stone', 'drain_pfc']);
    final tissue = ['panc_solid', 'sel'].contains(ind) || (ind == 'panc_cyst' && c(0.4));
    p.f.addAll({
      'indication': ind, 'indication_ok': 'yes', 'tissue_acq': tissue ? pick(['fna', 'fnb', 'fnb']) : 'none',
      if (tissue) ...{'needle': pick(['22G', '19G']), 'passes': 2 + r.nextInt(3), 'sample_adequate': c(0.8 + 0.15 * s) ? 'yes' : 'no', 'diagnostic': c(0.75 + 0.15 * s) ? 'yes' : 'no', 'path_pending': 'no'},
      if (ind.startsWith('staging')) 'tnm_documented': c(0.9) ? 'yes' : 'no',
      if (ind.startsWith('drain')) ...{'technical_success': c(0.93) ? 'yes' : 'no', 'clinical_success': c(0.85) ? 'yes' : 'no'},
    });
  });
  return out;
}
