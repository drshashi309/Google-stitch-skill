// Procedure forms, photo landmarks, adverse-event classification and quality-indicator definitions.
// Sources: ASGE/ACG 2024 (colonoscopy), ASGE/ACG 2026 (ERCP, Anderson et al. Am J Gastroenterol 2026;121:80-95),
// ACG/ASGE 2025 (EUS), ESGE 2016 / ASGE-ACG 2025 (EGD), AGREE + AIG-AGREE (Katrevula et al. Endosc Int Open 2024).
import 'models.dart';

enum FT { text, num, sel, ta, date }

typedef Opt = (String, String);
typedef Show = bool Function(Procedure p);

class Field {
  final String k, l;
  final FT t;
  final List<Opt> o;
  final bool req, auto;
  final Show? show;
  final num? min, max;
  const Field(this.k, this.l, this.t, {this.o = const [], this.req = false, this.auto = false, this.show, this.min, this.max});
  bool visible(Procedure p) => show == null || show!(p);
  String display(dynamic v) {
    if (v == null || '$v'.isEmpty) return '';
    if (o.isNotEmpty) {
      for (final x in o) {
        if (x.$1 == '$v') return x.$2;
      }
    }
    if (v is double && v == v.roundToDouble()) return v.toInt().toString();
    return '$v';
  }
}

const List<Opt> yn = [('', '—'), ('yes', 'Yes'), ('no', 'No')];
List<Opt> opt(List<Object> a) => [('', '—'), ...a.map((x) => x is Opt ? x : ('$x', '$x'))];

class ProcType {
  final String name, short;
  const ProcType(this.name, this.short);
}

const procTypes = {
  'colon': ProcType('Colonoscopy', 'Colon'),
  'egd': ProcType('Upper GI endoscopy (EGD)', 'EGD'),
  'ercp': ProcType('ERCP', 'ERCP'),
  'eus': ProcType('Endoscopic ultrasound (EUS)', 'EUS'),
};

dynamic fv(Procedure p, String k) => p.f[k];
String fs(Procedure p, String k) => p.f[k] == null ? '' : '${p.f[k]}';
double? fn(Procedure p, String k) {
  final v = p.f[k];
  if (v == null || '$v'.isEmpty) return null;
  if (v is num) return v.toDouble();
  return double.tryParse('$v');
}

bool isN(Procedure p, String k) => fn(p, k) != null;
double n0(Procedure p, String k) => fn(p, k) ?? 0;

final commonFields = <Field>[
  Field('asa', 'ASA class', FT.sel, o: opt(['I', 'II', 'III', 'IV', 'V'])),
  Field('sedation', 'Sedation', FT.sel, o: opt([('none', 'None'), ('topical', 'Topical only'), ('conscious', 'Conscious (midazolam/opioid)'), ('propofol', 'Propofol (anaesthetist)'), ('ga', 'General anaesthesia')])),
  Field('anticoag', 'Antithrombotics', FT.sel, o: opt([('none', 'None'), ('antiplatelet', 'Antiplatelet'), ('anticoagulant', 'Anticoagulant'), ('both', 'Both')])),
  Field('consent', 'Informed consent documented', FT.sel, o: yn, req: true),
  Field('scope', 'Endoscope / processor', FT.text),
];

final outcomeFields = <Field>[
  Field('findings', 'Findings', FT.ta),
  Field('diagnosis', 'Diagnosis / impression', FT.ta),
  Field('recommendations', 'Recommendations / follow-up plan', FT.ta),
  Field('comfort', 'Patient comfort (Gloucester 1–5)', FT.sel, o: opt([('1', '1 – None'), ('2', '2 – Minimal'), ('3', '3 – Mild'), ('4', '4 – Moderate'), ('5', '5 – Severe')])),
  Field('satisfaction', 'Patient satisfaction (1–10)', FT.num, min: 1, max: 10),
];

bool _removed(Procedure p) => n0(p, 'polyps_removed') > 0;
bool _tissue(Procedure p) => ['fna', 'fnb'].contains(fs(p, 'tissue_acq'));
bool _staging(Procedure p) => fs(p, 'indication').startsWith('staging');
bool _interv(Procedure p) => RegExp(r'^(drain_|gastro|celiac)').hasMatch(fs(p, 'indication'));

final colonFields = <Field>[
  Field('indication', 'Indication', FT.sel, req: true, o: opt([('screening', 'Screening (average risk)'), ('fit_positive', 'FIT / FOBT positive'), ('surveillance', 'Surveillance'), ('diagnostic', 'Diagnostic (symptoms)'), ('therapeutic', 'Therapeutic / known lesion'), ('emergency', 'Emergency'), ('ibd', 'IBD assessment')])),
  Field('cade', 'AI / CADe used', FT.sel, o: yn),
  Field('bbps_right', 'BBPS right (0–3)', FT.num, min: 0, max: 3, req: true),
  Field('bbps_transverse', 'BBPS transverse (0–3)', FT.num, min: 0, max: 3, req: true),
  Field('bbps_left', 'BBPS left (0–3)', FT.num, min: 0, max: 3, req: true),
  Field('cecum_reached', 'Caecum / TI reached', FT.sel, req: true, o: opt([('yes', 'Yes'), ('no', 'No'), ('excluded', 'Excluded (obstruction, severe colitis, planned limited)')])),
  Field('extent', 'Extent if incomplete', FT.text, show: (p) => fs(p, 'cecum_reached') == 'no'),
  Field('cecum_photo', 'Caecal landmarks photographed', FT.sel, o: yn, auto: true, show: (p) => fs(p, 'cecum_reached') == 'yes'),
  Field('withdrawal_min', 'Withdrawal time (min)', FT.num, auto: true, req: true),
  Field('polyps_detected', 'Polyps seen (n)', FT.num, min: 0),
  Field('polyps_removed', 'Polyps removed (n)', FT.num, min: 0),
  Field('polyps_retrieved', 'Polyps retrieved (n)', FT.num, min: 0, show: _removed),
  Field('polyps_3_9', 'Polyps 3–9 mm removed (n)', FT.num, min: 0, show: _removed),
  Field('cold_snare_3_9', '…of which by cold snare (n)', FT.num, min: 0, show: (p) => n0(p, 'polyps_3_9') > 0),
  Field('tattoo', 'Lesion tattooed', FT.sel, o: yn, show: _removed),
  Field('cancer', 'Suspected / proven cancer', FT.sel, o: yn),
  Field('histology_pending', 'Histology pending', FT.sel, o: yn, show: _removed),
  Field('adenomas', 'Adenomas (n, histology)', FT.num, min: 0, show: _removed),
  Field('ssl', 'Sessile serrated lesions (n)', FT.num, min: 0, show: _removed),
  Field('advanced_adenoma', 'Advanced adenoma (≥10 mm, villous, HGD)', FT.sel, o: yn, show: _removed),
  Field('surveillance', 'Recommended next colonoscopy', FT.sel, o: opt(['None needed', '1 year', '3 years', '5 years', '7–10 years', 'After histology'])),
];

final egdFields = <Field>[
  Field('indication', 'Indication', FT.sel, req: true, o: opt([('dyspepsia', 'Dyspepsia / epigastric pain'), ('gerd', 'Reflux symptoms'), ('dysphagia', 'Dysphagia / odynophagia'), ('ugib', 'Upper GI bleeding'), ('anaemia', 'Iron-deficiency anaemia'), ('barrett_surv', "Barrett's surveillance"), ('varices', 'Variceal screening / banding'), ('coeliac', 'Suspected coeliac disease'), ('eoe', 'Suspected eosinophilic oesophagitis'), ('ulcer_fu', 'Gastric ulcer follow-up'), ('cancer_surv', 'Gastric premalignant surveillance'), ('foreign_body', 'Foreign body / food bolus'), ('therapeutic', 'Therapeutic (dilatation, PEG, stent…)'), ('other', 'Other')])),
  Field('first_diagnostic', 'First diagnostic EGD for this indication', FT.sel, o: yn),
  Field('inspection_min', 'Procedure / inspection time (min)', FT.num, auto: true),
  Field('landmarks_n', 'Anatomical landmarks photographed (n)', FT.num, auto: true),
  Field('completed', 'Examination completed to D2', FT.sel, o: yn, req: true),
  Field('barrett', "Barrett's oesophagus seen", FT.sel, o: yn),
  Field('prague_c', 'Prague C (cm)', FT.num, min: 0, show: (p) => fs(p, 'barrett') == 'yes'),
  Field('prague_m', 'Prague M (cm)', FT.num, min: 0, show: (p) => fs(p, 'barrett') == 'yes'),
  Field('seattle', 'Seattle-protocol biopsies taken', FT.sel, o: yn, show: (p) => fs(p, 'barrett') == 'yes'),
  Field('esophagitis', 'Erosive oesophagitis', FT.sel, o: yn),
  Field('la_grade', 'Los Angeles grade', FT.sel, o: opt(['A', 'B', 'C', 'D']), show: (p) => fs(p, 'esophagitis') == 'yes'),
  Field('ulcer_bleed', 'Peptic ulcer with bleeding stigmata', FT.sel, o: yn),
  Field('forrest', 'Forrest class', FT.sel, o: opt(['Ia', 'Ib', 'IIa', 'IIb', 'IIc', 'III']), show: (p) => fs(p, 'ulcer_bleed') == 'yes'),
  Field('hemostasis', 'Haemostasis method', FT.sel, o: opt(['None', 'Injection + thermal', 'Clips', 'Injection + clips', 'Thermal', 'Over-the-scope clip', 'Haemostatic powder']), show: (p) => fs(p, 'ulcer_bleed') == 'yes'),
  Field('varices', 'Oesophageal varices', FT.sel, o: yn),
  Field('varix_grade', 'Variceal grade', FT.sel, o: opt(['Small', 'Medium', 'Large']), show: (p) => fs(p, 'varices') == 'yes'),
  Field('evl_bands', 'EVL bands applied (n)', FT.num, min: 0, show: (p) => fs(p, 'varices') == 'yes'),
  Field('duo_biopsies', 'Duodenal biopsies (n)', FT.num, min: 0),
  Field('eso_biopsies', 'Oesophageal biopsies (n)', FT.num, min: 0),
  Field('gastric_biopsies', 'Gastric biopsies (n, e.g. Sydney protocol)', FT.num, min: 0),
  Field('hp_test', 'H. pylori test done', FT.sel, o: yn),
  Field('cancer', 'Suspected / proven upper GI cancer', FT.sel, o: yn),
  Field('therapy', 'Therapy performed', FT.text),
];

final ercpFields = <Field>[
  Field('indication', 'Indication', FT.sel, req: true, o: opt([('cbd_stone', 'Choledocholithiasis'), ('cholangitis', 'Acute cholangitis'), ('mal_dist', 'Malignant distal biliary obstruction'), ('mal_hilar', 'Malignant hilar obstruction'), ('benign_stricture', 'Benign biliary stricture'), ('bile_leak', 'Bile leak'), ('stent_exchange', 'Stent exchange / removal'), ('pancreatic', 'Pancreatic duct therapy'), ('ampullectomy', 'Ampullectomy'), ('sod', 'Sphincter of Oddi dysfunction'), ('diagnostic', 'Diagnostic only'), ('other', 'Other')])),
  Field('indication_ok', 'Accepted indication documented', FT.sel, o: yn, req: true),
  Field('antibiotic_indicated', 'Prophylactic antibiotics indicated', FT.sel, o: yn),
  Field('antibiotic_given', 'Prophylactic antibiotics given', FT.sel, o: yn, show: (p) => fs(p, 'antibiotic_indicated') == 'yes'),
  Field('native_papilla', 'Native (intact) papilla', FT.sel, o: yn, req: true),
  Field('normal_anatomy', 'Normal (non-surgically altered) anatomy', FT.sel, o: yn),
  Field('target_duct', 'Duct of interest', FT.sel, o: opt([('bile', 'Bile duct'), ('pancreatic', 'Pancreatic duct')])),
  Field('deep_cannulation', 'Deep cannulation of duct of interest', FT.sel, o: yn, req: true),
  Field('cannulation_min', 'Time to deep cannulation (min)', FT.num, auto: true),
  Field('cannulation_attempts', 'Papillary contacts / attempts (n)', FT.num, min: 0),
  Field('pd_passages', 'Unintended PD wire passages / injections (n)', FT.num, min: 0),
  Field('precut', 'Precut sphincterotomy', FT.sel, o: yn),
  Field('sphincterotomy', 'Biliary sphincterotomy / sphincteroplasty', FT.sel, o: yn),
  Field('nsaid', 'Rectal indomethacin / diclofenac given', FT.sel, o: yn, req: true, show: (p) => fs(p, 'native_papilla') == 'yes'),
  Field('pep_high_risk', 'High risk for post-ERCP pancreatitis', FT.sel, o: yn),
  Field('pd_stent', 'Prophylactic pancreatic stent placed', FT.sel, o: yn, show: (p) => fs(p, 'pep_high_risk') == 'yes'),
  Field('stones', 'Extrahepatic bile duct stones present', FT.sel, o: yn),
  Field('stone_clearance', 'Complete stone clearance at this ERCP', FT.sel, o: yn, show: (p) => fs(p, 'stones') == 'yes'),
  Field('stone_technique', 'Stone technique', FT.sel, o: opt(['Balloon / basket', 'Large-balloon sphincteroplasty', 'Mechanical lithotripsy', 'Cholangioscopy-guided lithotripsy', 'Stent only']), show: (p) => fs(p, 'stones') == 'yes'),
  Field('stent', 'Stent placed', FT.sel, o: opt(['None', 'Plastic biliary', 'Uncovered SEMS', 'Covered SEMS', 'Pancreatic'])),
  Field('fluoro_min', 'Fluoroscopy time (min)', FT.num, min: 0),
  Field('radiation_dose', 'Radiation dose (DAP, Gy·cm²)', FT.num, min: 0),
  Field('radiation_documented', 'Radiation exposure documented', FT.sel, o: yn, req: true),
  Field('fu_hospital_visit', 'Unplanned hospital visit ≤30 days', FT.sel, o: yn),
  Field('fu_biliary_intervention', 'Unplanned biliary intervention ≤30 days', FT.sel, o: yn),
];

final eusFields = <Field>[
  Field('indication', 'Indication', FT.sel, req: true, o: opt([('panc_solid', 'Solid pancreatic lesion'), ('panc_cyst', 'Pancreatic cystic lesion'), ('cbd_stone', 'Suspected CBD stone'), ('staging_eso', 'Staging – oesophageal cancer'), ('staging_gastric', 'Staging – gastric cancer'), ('staging_rectal', 'Staging – rectal cancer'), ('staging_panc', 'Staging – pancreatic cancer'), ('sel', 'Subepithelial lesion'), ('lymph', 'Lymph node / mediastinal mass'), ('drain_pfc', 'Interventional – pancreatic fluid collection drainage'), ('drain_biliary', 'Interventional – biliary drainage (CDS/HGS)'), ('drain_gb', 'Interventional – gallbladder drainage'), ('gastroenterostomy', 'Interventional – gastroenterostomy'), ('celiac', 'Interventional – coeliac plexus block / neurolysis'), ('other', 'Other')])),
  Field('indication_ok', 'Appropriate indication documented', FT.sel, o: yn, req: true),
  Field('tissue_acq', 'Tissue acquisition', FT.sel, o: opt([('none', 'None'), ('fna', 'FNA'), ('fnb', 'FNB')])),
  Field('needle', 'Needle gauge', FT.sel, o: opt(['19G', '20G', '22G', '25G']), show: _tissue),
  Field('passes', 'Needle passes (n)', FT.num, min: 0, show: _tissue),
  Field('rose', 'Rapid on-site evaluation (ROSE)', FT.sel, o: yn, show: _tissue),
  Field('sample_adequate', 'Adequate sample obtained', FT.sel, o: yn, show: _tissue),
  Field('path_pending', 'Pathology pending', FT.sel, o: yn, show: _tissue),
  Field('diagnostic', 'Final cytology / histology diagnostic', FT.sel, o: yn, show: _tissue),
  Field('malignant', 'Malignancy confirmed', FT.sel, o: yn, show: _tissue),
  Field('tnm_documented', 'TNM stage documented', FT.sel, o: yn, show: _staging),
  Field('t_stage', 'uT stage', FT.sel, o: opt(['Tis', 'T1', 'T2', 'T3', 'T4']), show: _staging),
  Field('n_stage', 'uN stage', FT.sel, o: opt(['N0', 'N1', 'N2', 'N3']), show: _staging),
  Field('technical_success', 'Interventional technical success', FT.sel, o: yn, show: _interv),
  Field('clinical_success', 'Clinical success (≤30 days)', FT.sel, o: yn, show: _interv),
  Field('device', 'Device / stent used (e.g. LAMS)', FT.text, show: (p) => RegExp(r'^(drain_|gastro)').hasMatch(fs(p, 'indication'))),
  Field('fu_hospital_visit', 'Unplanned hospital visit ≤30 days', FT.sel, o: yn),
];

final procFields = {'colon': colonFields, 'egd': egdFields, 'ercp': ercpFields, 'eus': eusFields};

Field? fieldOf(String type, String k) {
  for (final f in [...procFields[type]!, ...commonFields, ...outcomeFields]) {
    if (f.k == k) return f;
  }
  return null;
}

// ---------- photo landmarks ----------
const landmarks = {
  'colon': ['Rectum (retroflexion)', 'Sigmoid', 'Descending', 'Splenic flexure', 'Transverse', 'Hepatic flexure', 'Ascending', 'Ileocaecal valve', 'Appendiceal orifice', 'Terminal ileum', 'Polyp', 'Polyp after resection', 'Lesion', 'Other'],
  'egd': ['Upper oesophagus', 'Lower oesophagus', 'Z-line / OGJ', 'Diaphragmatic pinch', 'Fundus & cardia (retroflexion)', 'Gastric body', 'Lesser curve / angulus', 'Antrum', 'Pylorus', 'Duodenal bulb (D1)', 'Second part duodenum (D2)', 'Lesion', 'Other'],
  'ercp': ['Papilla', 'Cholangiogram', 'Pancreatogram', 'Sphincterotomy', 'Stone extraction', 'Stent in situ', 'Cholangioscopy', 'Other'],
  'eus': ['Pancreatic head', 'Pancreatic body / tail', 'Uncinate', 'CBD', 'Gallbladder', 'Lesion', 'Lymph node', 'Needle in lesion', 'Stent / LAMS', 'Doppler', 'Elastography', 'Other'],
};
final egdPhotoSet = landmarks['egd']!.sublist(0, 11);

// ---------- timers ----------
const timerDefs = {
  'colon': [('start', 'Insertion start'), ('cecum', 'Caecum reached'), ('end', 'Scope out')],
  'egd': [('start', 'Start'), ('end', 'End')],
  'ercp': [('start', 'Start'), ('papilla', 'Papilla reached'), ('cannulated', 'Deep cannulation'), ('end', 'End')],
  'eus': [('start', 'Start'), ('end', 'End')],
};

/// Fill timer-derived fields (minutes, one decimal).
void applyTimers(Procedure p) {
  final t = p.timers;
  double m(String a, String b) => ((t[b]! - t[a]!) / 6000).round() / 10;
  if (p.type == 'colon' && t['cecum'] != null && t['end'] != null && t['end']! > t['cecum']!) p.f['withdrawal_min'] = m('cecum', 'end');
  if (p.type == 'egd' && t['start'] != null && t['end'] != null && t['end']! > t['start']!) p.f['inspection_min'] = m('start', 'end');
  if (p.type == 'ercp' && t['papilla'] != null && t['cannulated'] != null && t['cannulated']! > t['papilla']!) {
    p.f['cannulation_min'] = m('papilla', 'cannulated');
  }
}

/// Fill image-derived fields from the tags of captured images.
void deriveFromImages(Procedure p, Iterable<String> tags) {
  final s = tags.toSet();
  if (p.type == 'colon' && s.contains('Appendiceal orifice') && (s.contains('Ileocaecal valve') || s.contains('Terminal ileum'))) {
    p.f['cecum_photo'] = 'yes';
  }
  if (p.type == 'egd') p.f['landmarks_n'] = egdPhotoSet.where(s.contains).length;
}

// ---------- adverse events ----------
const aeTypes = ['Perforation', 'Bleeding', 'Post-ERCP pancreatitis', 'Cholangitis', 'Infection / sepsis', 'Cardiopulmonary / sedation-related', 'Aspiration', 'Stent migration / occlusion', 'Abdominal pain needing admission', 'Death', 'Other'];
const agree = [
  ('I', 'I – Deviation from standard course; no drugs beyond antiemetics, antipyretics, analgesics, electrolytes or physiotherapy; no intervention'),
  ('II', 'II – Needs other drug treatment (e.g. antibiotics, transfusion) without intervention'),
  ('IIIa', 'IIIa – Endoscopic / radiological / surgical intervention without general anaesthesia'),
  ('IIIb', 'IIIb – Intervention under general anaesthesia'),
  ('IVa', 'IVa – Life-threatening, ICU care, single-organ dysfunction'),
  ('IVb', 'IVb – Life-threatening, ICU care, multi-organ dysfunction'),
  ('V', 'V – Death'),
];
const asgeSeverity = [('', '—'), ('mild', 'Mild'), ('moderate', 'Moderate'), ('severe', 'Severe'), ('fatal', 'Fatal')];
const aeTiming = [('intra', 'Intra-procedure'), ('24h', '≤24 hours'), ('30d', '1–30 days')];

int gradeRank(String g) => agree.indexWhere((a) => a.$1 == g);

/// AIG-AGREE economic suffix: extra cost as a multiple of the baseline procedure cost.
String aigSuffix(num? cost, num base) {
  if (cost == null || cost <= 0 || base <= 0) return '';
  final x = cost / base;
  return x <= 1.5 ? 'α' : x <= 5 ? 'β' : x <= 20 ? 'γ' : x <= 50 ? 'δ' : 'ε';
}

bool hasAE(Procedure p, RegExp re, [String? minGrade]) =>
    p.aes.any((a) => re.hasMatch(a.type) && (minGrade == null || gradeRank(a.agree) >= gradeRank(minGrade)));

// ---------- quality indicators ----------
enum QK { count, prop, mean, ratio, per1000 }

class QSettings {
  final int adrMinAge, minN, adrMinN;
  final String adrScope; // all | screening
  const QSettings({this.adrMinAge = 45, this.adrScope = 'all', this.minN = 75, this.adrMinN = 100});
}

typedef Pred = bool Function(Procedure p, QSettings s);

class QI {
  final String k, l, src;
  final QK kind;
  final bool lower; // lower is better
  final (num?, num?) t; // (minimum, aspirational): % for prop/ratio, raw units otherwise
  final Pred? den, nm;
  final double Function(Procedure p)? val, sumDen, sumNum;
  const QI(this.k, this.l, this.kind, this.t, this.src, {this.lower = false, this.den, this.nm, this.val, this.sumDen, this.sumNum});
}

const adrScopes = {
  'all': ['screening', 'fit_positive', 'surveillance', 'diagnostic'],
  'screening': ['screening', 'fit_positive'],
};

bool adrElig(Procedure p, QSettings s) {
  final age = p.age;
  return age != null && age >= s.adrMinAge && adrScopes[s.adrScope]!.contains(fs(p, 'indication')) &&
      fs(p, 'histology_pending') != 'yes' && (isN(p, 'adenomas') || !(n0(p, 'polyps_removed') > 0));
}

bool fuDone(Procedure p) => p.fu30.done && p.fu30.status != 'unreachable';
bool _yn(Procedure p, String k) => ['yes', 'no'].contains(fs(p, k));
bool _all(Procedure p, QSettings s) => true;

final qiDefs = <String, List<QI>>{
  'colon': [
    QI('volume', 'Colonoscopies (last 12 months)', QK.count, (100, 100), 'Unit target (per endoscopist per year)'),
    QI('adr', 'Adenoma detection rate', QK.prop, (35, 35), 'ASGE/ACG 2024', den: adrElig, nm: (p, s) => n0(p, 'adenomas') > 0),
    QI('apc', 'Adenomas per colonoscopy', QK.mean, (0.6, 0.6), 'ASGE/ACG 2024', den: adrElig, val: (p) => n0(p, 'adenomas')),
    QI('ssldr', 'SSL detection rate', QK.prop, (6, 6), 'ASGE/ACG 2024', den: adrElig, nm: (p, s) => n0(p, 'ssl') > 0),
    QI('cade', 'AI / CADe used (eligible colonoscopies)', QK.prop, (null, null), 'Track (no guideline target)', den: adrElig, nm: (p, s) => fs(p, 'cade') == 'yes'),
    QI('cir', 'Caecal intubation rate', QK.prop, (95, 95), 'ASGE/ACG 2024', den: (p, s) => _yn(p, 'cecum_reached'), nm: (p, s) => fs(p, 'cecum_reached') == 'yes'),
    QI('photo', 'Caecal photo-documentation', QK.prop, (95, 95), 'Unit default', den: (p, s) => fs(p, 'cecum_reached') == 'yes', nm: (p, s) => fs(p, 'cecum_photo') == 'yes'),
    QI('prep', 'Adequate bowel prep (BBPS ≥2 each segment)', QK.prop, (90, 90), 'ASGE/ACG 2024',
        den: (p, s) => isN(p, 'bbps_right') && isN(p, 'bbps_transverse') && isN(p, 'bbps_left'),
        nm: (p, s) => n0(p, 'bbps_right') >= 2 && n0(p, 'bbps_transverse') >= 2 && n0(p, 'bbps_left') >= 2),
    QI('wt', 'Mean withdrawal time, normal exams (min)', QK.mean, (8, 8), 'ASGE/ACG 2024',
        den: (p, s) => fs(p, 'cecum_reached') == 'yes' && !['therapeutic', 'emergency'].contains(fs(p, 'indication')) && !(n0(p, 'polyps_removed') > 0) && isN(p, 'withdrawal_min'),
        val: (p) => n0(p, 'withdrawal_min')),
    QI('cold', 'Cold snare for 3–9 mm polyps', QK.ratio, (90, 90), 'ASGE/ACG 2024',
        sumDen: (p) => n0(p, 'polyps_3_9'), sumNum: (p) => n0(p, 'cold_snare_3_9').clamp(0, n0(p, 'polyps_3_9')).toDouble()),
    QI('retr', 'Polyp retrieval rate', QK.ratio, (95, 95), 'Unit default',
        sumDen: (p) => isN(p, 'polyps_retrieved') ? n0(p, 'polyps_removed') : 0,
        sumNum: (p) => isN(p, 'polyps_retrieved') ? n0(p, 'polyps_retrieved').clamp(0, n0(p, 'polyps_removed')).toDouble() : 0),
    QI('perf', 'Perforation (per 1000)', QK.per1000, (1, 1), 'ASGE/ACG 2024', lower: true, den: _all, nm: (p, s) => hasAE(p, RegExp('Perforation'))),
    QI('bleed', 'Post-polypectomy bleeding needing treatment', QK.prop, (1, 1), 'ASGE/ACG 2024', lower: true,
        den: (p, s) => n0(p, 'polyps_removed') > 0, nm: (p, s) => hasAE(p, RegExp('Bleeding'), 'II')),
    QI('pain', 'Moderate/severe discomfort', QK.prop, (10, 10), 'BSG/JAG', lower: true, den: (p, s) => isN(p, 'comfort'), nm: (p, s) => n0(p, 'comfort') >= 4),
    QI('fu', '30-day follow-up completed', QK.prop, (90, 90), 'Unit default (AIG audit model)', den: (p, s) => daysSince(p.date) >= 30, nm: (p, s) => fuDone(p)),
  ],
  'egd': [
    QI('volume', 'EGDs (last 12 months)', QK.count, (null, null), ''),
    QI('time7', 'Inspection time ≥7 min (first diagnostic EGD)', QK.prop, (90, 90), 'ESGE 2016 / ASGE-ACG 2025 – verify',
        den: (p, s) => fs(p, 'first_diagnostic') == 'yes' && isN(p, 'inspection_min'), nm: (p, s) => n0(p, 'inspection_min') >= 7),
    QI('photo', 'Complete photo-documentation (≥8 landmarks)', QK.prop, (90, 90), 'ESGE 2016 – verify', den: (p, s) => fs(p, 'completed') == 'yes', nm: (p, s) => n0(p, 'landmarks_n') >= 8),
    QI('complete', 'Examination completed to D2', QK.prop, (95, 95), 'Unit default', den: (p, s) => _yn(p, 'completed'), nm: (p, s) => fs(p, 'completed') == 'yes'),
    QI('prague', "Prague C&M recorded when Barrett's seen", QK.prop, (90, 90), 'ESGE 2016 – verify', den: (p, s) => fs(p, 'barrett') == 'yes', nm: (p, s) => isN(p, 'prague_c') && isN(p, 'prague_m')),
    QI('seattle', "Seattle-protocol biopsies in Barrett's", QK.prop, (90, 90), 'ESGE 2016 – verify', den: (p, s) => fs(p, 'barrett') == 'yes', nm: (p, s) => fs(p, 'seattle') == 'yes'),
    QI('la', 'LA grade recorded in oesophagitis', QK.prop, (90, 90), 'ESGE 2016 – verify', den: (p, s) => fs(p, 'esophagitis') == 'yes', nm: (p, s) => fs(p, 'la_grade').isNotEmpty),
    QI('forrest', 'Forrest class recorded in ulcer bleeding', QK.prop, (90, 90), 'Unit default – verify', den: (p, s) => fs(p, 'ulcer_bleed') == 'yes', nm: (p, s) => fs(p, 'forrest').isNotEmpty),
    QI('coeliac', '≥4 duodenal biopsies for suspected coeliac', QK.prop, (90, 90), 'ASGE-ACG 2025 – verify', den: (p, s) => fs(p, 'indication') == 'coeliac', nm: (p, s) => n0(p, 'duo_biopsies') >= 4),
    QI('eoe', '≥6 oesophageal biopsies for suspected EoE', QK.prop, (90, 90), 'ASGE-ACG 2025 – verify', den: (p, s) => fs(p, 'indication') == 'eoe', nm: (p, s) => n0(p, 'eso_biopsies') >= 6),
    QI('ae', 'Adverse events (AGREE ≥ II)', QK.prop, (null, null), 'Track', lower: true, den: _all, nm: (p, s) => p.aes.any((a) => gradeRank(a.agree) >= 1)),
    QI('pain', 'Moderate/severe discomfort', QK.prop, (10, 10), 'Unit default', lower: true, den: (p, s) => isN(p, 'comfort'), nm: (p, s) => n0(p, 'comfort') >= 4),
    QI('fu', '30-day follow-up completed', QK.prop, (90, 90), 'Unit default (AIG audit model)', den: (p, s) => daysSince(p.date) >= 30, nm: (p, s) => fuDone(p)),
  ],
  'ercp': [
    QI('volume', 'ERCPs (last 12 months)', QK.count, (null, null), ''),
    QI('indic', 'Accepted indication documented', QK.prop, (98, 98), 'ASGE/ACG 2026 (priority)', den: _all, nm: (p, s) => fs(p, 'indication_ok') == 'yes'),
    QI('consent', 'Consent incl. ERCP-specific risks documented', QK.prop, (98, 98), 'ASGE/ACG 2026', den: _all, nm: (p, s) => fs(p, 'consent') == 'yes'),
    QI('abx', 'Prophylactic antibiotics when indicated', QK.prop, (98, 98), 'ASGE/ACG 2026', den: (p, s) => fs(p, 'antibiotic_indicated') == 'yes', nm: (p, s) => fs(p, 'antibiotic_given') == 'yes'),
    QI('cann', 'Deep cannulation, native papilla', QK.prop, (90, 90), 'ASGE/ACG 2026 (priority)', den: (p, s) => fs(p, 'native_papilla') == 'yes' && _yn(p, 'deep_cannulation'), nm: (p, s) => fs(p, 'deep_cannulation') == 'yes'),
    QI('rad', 'Radiation exposure documented', QK.prop, (98, 98), 'ASGE/ACG 2026', den: _all, nm: (p, s) => fs(p, 'radiation_documented') == 'yes'),
    QI('stone', 'CBD stone clearance, normal anatomy', QK.prop, (90, 90), 'ASGE/ACG 2026 (priority)', den: (p, s) => fs(p, 'stones') == 'yes' && fs(p, 'normal_anatomy') != 'no', nm: (p, s) => fs(p, 'stone_clearance') == 'yes'),
    QI('nsaid', 'Rectal NSAID, intact papilla', QK.prop, (90, 90), 'ASGE/ACG 2026 (priority)', den: (p, s) => fs(p, 'native_papilla') == 'yes', nm: (p, s) => fs(p, 'nsaid') == 'yes'),
    QI('pdstent', 'PD stent use documented in high-risk cases', QK.prop, (98, 98), 'ASGE/ACG 2026', den: (p, s) => fs(p, 'pep_high_risk') == 'yes', nm: (p, s) => _yn(p, 'pd_stent')),
    QI('visit', 'Unplanned hospital visit ≤30 days', QK.prop, (15, 15), 'ASGE/ACG 2026 (priority)', lower: true, den: (p, s) => fuDone(p) || fs(p, 'fu_hospital_visit').isNotEmpty, nm: (p, s) => fs(p, 'fu_hospital_visit') == 'yes'),
    QI('reint', 'Unplanned biliary intervention ≤30 days', QK.prop, (15, 15), 'ASGE/ACG 2026', lower: true, den: (p, s) => fuDone(p) || fs(p, 'fu_biliary_intervention').isNotEmpty, nm: (p, s) => fs(p, 'fu_biliary_intervention') == 'yes'),
    QI('pep', 'Post-ERCP pancreatitis rate', QK.prop, (null, null), 'Track (2026: tracked in ≥95%)', lower: true, den: _all, nm: (p, s) => hasAE(p, RegExp('pancreatitis', caseSensitive: false))),
    QI('bleed', 'Post-sphincterotomy bleeding', QK.prop, (null, null), 'Track', lower: true, den: (p, s) => fs(p, 'sphincterotomy') == 'yes', nm: (p, s) => hasAE(p, RegExp('Bleeding'))),
    QI('chol', 'Cholangitis ≤30 days', QK.prop, (null, null), 'Track', lower: true, den: _all, nm: (p, s) => hasAE(p, RegExp('Cholangitis'))),
    QI('fu', '30-day outcome tracked', QK.prop, (95, 95), 'ASGE/ACG 2026', den: (p, s) => daysSince(p.date) >= 30, nm: (p, s) => fuDone(p)),
  ],
  'eus': [
    QI('volume', 'EUS procedures (last 12 months)', QK.count, (null, null), ''),
    QI('indic', 'Appropriate indication documented', QK.prop, (98, 98), 'ACG/ASGE – verify', den: _all, nm: (p, s) => fs(p, 'indication_ok') == 'yes'),
    QI('tnm', 'TNM stage documented in cancer staging', QK.prop, (98, 98), 'ACG/ASGE – verify', den: (p, s) => fs(p, 'indication').startsWith('staging'), nm: (p, s) => fs(p, 'tnm_documented') == 'yes'),
    QI('adequate', 'Adequate sample rate (tissue acquisition)', QK.prop, (85, 85), 'ACG/ASGE – verify', den: (p, s) => _tissue(p) && _yn(p, 'sample_adequate'), nm: (p, s) => fs(p, 'sample_adequate') == 'yes'),
    QI('dxyield', 'Diagnostic yield, solid pancreatic lesions', QK.prop, (70, 85), 'ACG/ASGE – verify',
        den: (p, s) => fs(p, 'indication') == 'panc_solid' && _tissue(p) && fs(p, 'path_pending') != 'yes' && _yn(p, 'diagnostic'), nm: (p, s) => fs(p, 'diagnostic') == 'yes'),
    QI('techsucc', 'Interventional EUS technical success', QK.prop, (90, 90), 'Unit default – verify vs ACG/ASGE 2025', den: (p, s) => _yn(p, 'technical_success'), nm: (p, s) => fs(p, 'technical_success') == 'yes'),
    QI('clinsucc', 'Interventional EUS clinical success', QK.prop, (null, null), 'Track', den: (p, s) => _yn(p, 'clinical_success'), nm: (p, s) => fs(p, 'clinical_success') == 'yes'),
    QI('pancfna', 'Pancreatitis after pancreatic FNA/FNB', QK.prop, (2, 2), 'Unit default – verify', lower: true,
        den: (p, s) => fs(p, 'indication').startsWith('panc') && _tissue(p), nm: (p, s) => hasAE(p, RegExp('pancreatitis', caseSensitive: false))),
    QI('ae', 'Adverse events (AGREE ≥ II)', QK.prop, (null, null), 'Track', lower: true, den: _all, nm: (p, s) => p.aes.any((a) => gradeRank(a.agree) >= 1)),
    QI('visit', 'Unplanned hospital visit ≤30 days', QK.prop, (null, null), 'Track', lower: true, den: (p, s) => fuDone(p) || fs(p, 'fu_hospital_visit').isNotEmpty, nm: (p, s) => fs(p, 'fu_hospital_visit') == 'yes'),
    QI('fu', '30-day follow-up completed', QK.prop, (90, 90), 'Unit default (AIG audit model)', den: (p, s) => daysSince(p.date) >= 30, nm: (p, s) => fuDone(p)),
  ],
};
