/* EndoQI Capture - procedure schemas, landmark lists and quality-indicator definitions.
   Field types: text, num, sel, yn, ta (textarea), date.  show(p) = when to display.  auto = filled by timers/images. */
"use strict";

const YN = [["", "—"], ["yes", "Yes"], ["no", "No"]];
const opt = arr => [["", "—"]].concat(arr.map(x => Array.isArray(x) ? x : [x, x]));

const PROC_TYPES = {
  colon: { name: "Colonoscopy", short: "Colon", color: "#0f5c8c" },
  egd:   { name: "Upper GI endoscopy (EGD)", short: "EGD", color: "#7a3e9d" },
  ercp:  { name: "ERCP", short: "ERCP", color: "#b45309" },
  eus:   { name: "Endoscopic ultrasound (EUS)", short: "EUS", color: "#047857" }
};

/* ---------- fields common to every procedure ---------- */
const COMMON_FIELDS = [
  { k: "asa", l: "ASA class", t: "sel", o: opt(["I", "II", "III", "IV", "V"]) },
  { k: "sedation", l: "Sedation", t: "sel", o: opt([["none", "None"], ["topical", "Topical only"], ["conscious", "Conscious (midazolam/opioid)"], ["propofol", "Propofol (anaesthetist)"], ["ga", "General anaesthesia"]]) },
  { k: "anticoag", l: "Antithrombotics", t: "sel", o: opt([["none", "None"], ["antiplatelet", "Antiplatelet"], ["anticoagulant", "Anticoagulant"], ["both", "Both"]]) },
  { k: "consent", l: "Informed consent documented", t: "sel", o: YN, req: 1 },
  { k: "scope", l: "Endoscope / processor", t: "text" }
];
const OUTCOME_FIELDS = [
  { k: "findings", l: "Findings (free text)", t: "ta" },
  { k: "diagnosis", l: "Diagnosis / impression", t: "ta" },
  { k: "recommendations", l: "Recommendations / follow-up plan", t: "ta" },
  { k: "comfort", l: "Patient comfort (Gloucester 1–5)", t: "sel", o: opt([["1", "1 – None"], ["2", "2 – Minimal"], ["3", "3 – Mild"], ["4", "4 – Moderate"], ["5", "5 – Severe"]]) },
  { k: "satisfaction", l: "Patient satisfaction (1–10)", t: "num", min: 1, max: 10 }
];

/* ---------- colonoscopy ---------- */
const COLON_FIELDS = [
  { k: "indication", l: "Indication", t: "sel", req: 1, o: opt([["screening", "Screening (average risk)"], ["fit_positive", "FIT / FOBT positive"], ["surveillance", "Surveillance"], ["diagnostic", "Diagnostic (symptoms)"], ["therapeutic", "Therapeutic / known lesion"], ["emergency", "Emergency"], ["ibd", "IBD assessment"]]) },
  { k: "cade", l: "AI / CADe used", t: "sel", o: YN },
  { k: "bbps_right", l: "BBPS right (0–3)", t: "num", min: 0, max: 3, req: 1 },
  { k: "bbps_transverse", l: "BBPS transverse (0–3)", t: "num", min: 0, max: 3, req: 1 },
  { k: "bbps_left", l: "BBPS left (0–3)", t: "num", min: 0, max: 3, req: 1 },
  { k: "cecum_reached", l: "Caecum / TI reached", t: "sel", req: 1, o: opt([["yes", "Yes"], ["no", "No"], ["excluded", "Excluded (obstruction, severe colitis, planned limited)"]]) },
  { k: "extent", l: "Extent if incomplete", t: "text", show: p => p.f.cecum_reached === "no" },
  { k: "cecum_photo", l: "Caecal landmarks photographed", t: "sel", o: YN, auto: 1, show: p => p.f.cecum_reached === "yes" },
  { k: "withdrawal_min", l: "Withdrawal time (min)", t: "num", auto: 1, req: 1 },
  { k: "polyps_detected", l: "Polyps seen (n)", t: "num", min: 0 },
  { k: "polyps_removed", l: "Polyps removed (n)", t: "num", min: 0 },
  { k: "polyps_retrieved", l: "Polyps retrieved (n)", t: "num", min: 0, show: p => +p.f.polyps_removed > 0 },
  { k: "polyps_3_9", l: "Polyps 3–9 mm removed (n)", t: "num", min: 0, show: p => +p.f.polyps_removed > 0 },
  { k: "cold_snare_3_9", l: "…of which by cold snare (n)", t: "num", min: 0, show: p => +p.f.polyps_3_9 > 0 },
  { k: "tattoo", l: "Lesion tattooed", t: "sel", o: YN, show: p => +p.f.polyps_removed > 0 },
  { k: "cancer", l: "Suspected / proven cancer", t: "sel", o: YN },
  { k: "histology_pending", l: "Histology pending", t: "sel", o: YN, show: p => +p.f.polyps_removed > 0 },
  { k: "adenomas", l: "Adenomas (n, histology)", t: "num", min: 0, show: p => +p.f.polyps_removed > 0 },
  { k: "ssl", l: "Sessile serrated lesions (n)", t: "num", min: 0, show: p => +p.f.polyps_removed > 0 },
  { k: "advanced_adenoma", l: "Advanced adenoma (≥10 mm, villous, HGD)", t: "sel", o: YN, show: p => +p.f.polyps_removed > 0 },
  { k: "surveillance", l: "Recommended next colonoscopy", t: "sel", o: opt(["None needed", "1 year", "3 years", "5 years", "7–10 years", "After histology"]) }
];

/* ---------- upper GI ---------- */
const EGD_FIELDS = [
  { k: "indication", l: "Indication", t: "sel", req: 1, o: opt([["dyspepsia", "Dyspepsia / epigastric pain"], ["gerd", "Reflux symptoms"], ["dysphagia", "Dysphagia / odynophagia"], ["ugib", "Upper GI bleeding"], ["anaemia", "Iron-deficiency anaemia"], ["barrett_surv", "Barrett's surveillance"], ["varices", "Variceal screening / banding"], ["coeliac", "Suspected coeliac disease"], ["eoe", "Suspected eosinophilic oesophagitis"], ["ulcer_fu", "Gastric ulcer follow-up"], ["cancer_surv", "Gastric premalignant surveillance"], ["foreign_body", "Foreign body / food bolus"], ["therapeutic", "Therapeutic (dilatation, PEG, stent…)"], ["other", "Other"]]) },
  { k: "first_diagnostic", l: "First diagnostic EGD for this indication", t: "sel", o: YN },
  { k: "inspection_min", l: "Procedure / inspection time (min)", t: "num", auto: 1 },
  { k: "landmarks_n", l: "Anatomical landmarks photographed (n)", t: "num", auto: 1 },
  { k: "completed", l: "Examination completed to D2", t: "sel", o: YN, req: 1 },
  { k: "barrett", l: "Barrett's oesophagus seen", t: "sel", o: YN },
  { k: "prague_c", l: "Prague C (cm)", t: "num", min: 0, show: p => p.f.barrett === "yes" },
  { k: "prague_m", l: "Prague M (cm)", t: "num", min: 0, show: p => p.f.barrett === "yes" },
  { k: "seattle", l: "Seattle-protocol biopsies taken", t: "sel", o: YN, show: p => p.f.barrett === "yes" },
  { k: "esophagitis", l: "Erosive oesophagitis", t: "sel", o: YN },
  { k: "la_grade", l: "Los Angeles grade", t: "sel", o: opt(["A", "B", "C", "D"]), show: p => p.f.esophagitis === "yes" },
  { k: "ulcer_bleed", l: "Peptic ulcer with bleeding stigmata", t: "sel", o: YN },
  { k: "forrest", l: "Forrest class", t: "sel", o: opt(["Ia", "Ib", "IIa", "IIb", "IIc", "III"]), show: p => p.f.ulcer_bleed === "yes" },
  { k: "hemostasis", l: "Haemostasis method", t: "sel", o: opt(["None", "Injection + thermal", "Clips", "Injection + clips", "Thermal", "Over-the-scope clip", "Haemostatic powder"]), show: p => p.f.ulcer_bleed === "yes" },
  { k: "varices", l: "Oesophageal varices", t: "sel", o: YN },
  { k: "varix_grade", l: "Variceal grade", t: "sel", o: opt(["Small", "Medium", "Large"]), show: p => p.f.varices === "yes" },
  { k: "evl_bands", l: "EVL bands applied (n)", t: "num", min: 0, show: p => p.f.varices === "yes" },
  { k: "duo_biopsies", l: "Duodenal biopsies (n)", t: "num", min: 0 },
  { k: "eso_biopsies", l: "Oesophageal biopsies (n)", t: "num", min: 0 },
  { k: "gastric_biopsies", l: "Gastric biopsies (n, e.g. Sydney protocol)", t: "num", min: 0 },
  { k: "hp_test", l: "H. pylori test done", t: "sel", o: YN },
  { k: "cancer", l: "Suspected / proven upper GI cancer", t: "sel", o: YN },
  { k: "therapy", l: "Therapy performed", t: "text" }
];

/* ---------- ERCP (ASGE/ACG 2026 quality indicators) ---------- */
const ERCP_FIELDS = [
  { k: "indication", l: "Indication", t: "sel", req: 1, o: opt([["cbd_stone", "Choledocholithiasis"], ["cholangitis", "Acute cholangitis"], ["mal_dist", "Malignant distal biliary obstruction"], ["mal_hilar", "Malignant hilar obstruction"], ["benign_stricture", "Benign biliary stricture"], ["bile_leak", "Bile leak"], ["stent_exchange", "Stent exchange / removal"], ["pancreatic", "Pancreatic duct therapy"], ["ampullectomy", "Ampullectomy"], ["sod", "Sphincter of Oddi dysfunction"], ["diagnostic", "Diagnostic only"], ["other", "Other"]]) },
  { k: "indication_ok", l: "Accepted indication documented", t: "sel", o: YN, req: 1 },
  { k: "antibiotic_indicated", l: "Prophylactic antibiotics indicated", t: "sel", o: YN },
  { k: "antibiotic_given", l: "Prophylactic antibiotics given", t: "sel", o: YN, show: p => p.f.antibiotic_indicated === "yes" },
  { k: "native_papilla", l: "Native (intact) papilla", t: "sel", o: YN, req: 1 },
  { k: "normal_anatomy", l: "Normal (non-surgically altered) anatomy", t: "sel", o: YN },
  { k: "target_duct", l: "Duct of interest", t: "sel", o: opt([["bile", "Bile duct"], ["pancreatic", "Pancreatic duct"]]) },
  { k: "deep_cannulation", l: "Deep cannulation of duct of interest", t: "sel", o: YN, req: 1 },
  { k: "cannulation_min", l: "Time to deep cannulation (min)", t: "num", auto: 1 },
  { k: "cannulation_attempts", l: "Papillary contacts / attempts (n)", t: "num", min: 0 },
  { k: "pd_passages", l: "Unintended PD wire passages / injections (n)", t: "num", min: 0 },
  { k: "precut", l: "Precut sphincterotomy", t: "sel", o: YN },
  { k: "sphincterotomy", l: "Biliary sphincterotomy / sphincteroplasty", t: "sel", o: YN },
  { k: "nsaid", l: "Rectal indomethacin / diclofenac given", t: "sel", o: YN, show: p => p.f.native_papilla === "yes", req: 1 },
  { k: "pep_high_risk", l: "High risk for post-ERCP pancreatitis", t: "sel", o: YN },
  { k: "pd_stent", l: "Prophylactic pancreatic stent placed", t: "sel", o: YN, show: p => p.f.pep_high_risk === "yes" },
  { k: "stones", l: "Extrahepatic bile duct stones present", t: "sel", o: YN },
  { k: "stone_clearance", l: "Complete stone clearance at this ERCP", t: "sel", o: YN, show: p => p.f.stones === "yes" },
  { k: "stone_technique", l: "Stone technique", t: "sel", o: opt(["Balloon / basket", "Large-balloon sphincteroplasty", "Mechanical lithotripsy", "Cholangioscopy-guided lithotripsy", "Stent only"]), show: p => p.f.stones === "yes" },
  { k: "stent", l: "Stent placed", t: "sel", o: opt(["None", "Plastic biliary", "Uncovered SEMS", "Covered SEMS", "Pancreatic"]) },
  { k: "fluoro_min", l: "Fluoroscopy time (min)", t: "num", min: 0 },
  { k: "radiation_dose", l: "Radiation dose (DAP, Gy·cm²)", t: "num", min: 0 },
  { k: "radiation_documented", l: "Radiation exposure documented", t: "sel", o: YN, req: 1 },
  { k: "fu_hospital_visit", l: "Unplanned hospital visit ≤30 days", t: "sel", o: YN },
  { k: "fu_biliary_intervention", l: "Unplanned biliary intervention ≤30 days", t: "sel", o: YN }
];

/* ---------- EUS ---------- */
const EUS_FIELDS = [
  { k: "indication", l: "Indication", t: "sel", req: 1, o: opt([["panc_solid", "Solid pancreatic lesion"], ["panc_cyst", "Pancreatic cystic lesion"], ["cbd_stone", "Suspected CBD stone"], ["staging_eso", "Staging – oesophageal cancer"], ["staging_gastric", "Staging – gastric cancer"], ["staging_rectal", "Staging – rectal cancer"], ["staging_panc", "Staging – pancreatic cancer"], ["sel", "Subepithelial lesion"], ["lymph", "Lymph node / mediastinal mass"], ["drain_pfc", "Interventional – pancreatic fluid collection drainage"], ["drain_biliary", "Interventional – biliary drainage (CDS/HGS)"], ["drain_gb", "Interventional – gallbladder drainage"], ["gastroenterostomy", "Interventional – gastroenterostomy"], ["celiac", "Interventional – coeliac plexus block / neurolysis"], ["other", "Other"]]) },
  { k: "indication_ok", l: "Appropriate indication documented", t: "sel", o: YN, req: 1 },
  { k: "tissue_acq", l: "Tissue acquisition", t: "sel", o: opt([["none", "None"], ["fna", "FNA"], ["fnb", "FNB"]]) },
  { k: "needle", l: "Needle gauge", t: "sel", o: opt(["19G", "20G", "22G", "25G"]), show: p => ["fna", "fnb"].includes(p.f.tissue_acq) },
  { k: "passes", l: "Needle passes (n)", t: "num", min: 0, show: p => ["fna", "fnb"].includes(p.f.tissue_acq) },
  { k: "rose", l: "Rapid on-site evaluation (ROSE)", t: "sel", o: YN, show: p => ["fna", "fnb"].includes(p.f.tissue_acq) },
  { k: "sample_adequate", l: "Adequate sample obtained", t: "sel", o: YN, show: p => ["fna", "fnb"].includes(p.f.tissue_acq) },
  { k: "path_pending", l: "Pathology pending", t: "sel", o: YN, show: p => ["fna", "fnb"].includes(p.f.tissue_acq) },
  { k: "diagnostic", l: "Final cytology / histology diagnostic", t: "sel", o: YN, show: p => ["fna", "fnb"].includes(p.f.tissue_acq) },
  { k: "malignant", l: "Malignancy confirmed", t: "sel", o: YN, show: p => ["fna", "fnb"].includes(p.f.tissue_acq) },
  { k: "tnm_documented", l: "TNM stage documented", t: "sel", o: YN, show: p => String(p.f.indication).startsWith("staging") },
  { k: "t_stage", l: "uT stage", t: "sel", o: opt(["Tis", "T1", "T2", "T3", "T4"]), show: p => String(p.f.indication).startsWith("staging") },
  { k: "n_stage", l: "uN stage", t: "sel", o: opt(["N0", "N1", "N2", "N3"]), show: p => String(p.f.indication).startsWith("staging") },
  { k: "technical_success", l: "Interventional technical success", t: "sel", o: YN, show: p => /^(drain_|gastro|celiac)/.test(p.f.indication || "") },
  { k: "clinical_success", l: "Clinical success (≤30 days)", t: "sel", o: YN, show: p => /^(drain_|gastro|celiac)/.test(p.f.indication || "") },
  { k: "device", l: "Device / stent used (e.g. LAMS)", t: "text", show: p => /^(drain_|gastro)/.test(p.f.indication || "") },
  { k: "fu_hospital_visit", l: "Unplanned hospital visit ≤30 days", t: "sel", o: YN }
];

const PROC_FIELDS = { colon: COLON_FIELDS, egd: EGD_FIELDS, ercp: ERCP_FIELDS, eus: EUS_FIELDS };

/* ---------- photo-documentation landmarks ---------- */
const LANDMARKS = {
  colon: ["Rectum (retroflexion)", "Sigmoid", "Descending", "Splenic flexure", "Transverse", "Hepatic flexure", "Ascending", "Ileocaecal valve", "Appendiceal orifice", "Terminal ileum", "Polyp", "Polyp after resection", "Lesion", "Other"],
  egd: ["Upper oesophagus", "Lower oesophagus", "Z-line / OGJ", "Diaphragmatic pinch", "Fundus & cardia (retroflexion)", "Gastric body", "Lesser curve / angulus", "Antrum", "Pylorus", "Duodenal bulb (D1)", "Second part duodenum (D2)", "Lesion", "Other"],
  ercp: ["Papilla", "Cholangiogram", "Pancreatogram", "Sphincterotomy", "Stone extraction", "Stent in situ", "Cholangioscopy", "Other"],
  eus: ["Pancreatic head", "Pancreatic body / tail", "Uncinate", "CBD", "Gallbladder", "Lesion", "Lymph node", "Needle in lesion", "Stent / LAMS", "Doppler", "Elastography", "Other"]
};
const CECAL_LANDMARKS = ["Ileocaecal valve", "Appendiceal orifice", "Terminal ileum"];
const EGD_PHOTO_SET = LANDMARKS.egd.slice(0, 11);  // 11 standard stations

/* ---------- adverse events (ASGE lexicon + AGREE + AIG-AGREE economic suffix) ---------- */
const AE_TYPES = ["Perforation", "Bleeding", "Post-ERCP pancreatitis", "Cholangitis", "Infection / sepsis", "Cardiopulmonary / sedation-related", "Aspiration", "Stent migration / occlusion", "Abdominal pain needing admission", "Death", "Other"];
const AGREE = [
  ["I", "I – Deviation from standard course; no drugs beyond antiemetics, antipyretics, analgesics, electrolytes, or physiotherapy; no intervention"],
  ["II", "II – Needs other drug treatment (e.g. antibiotics, transfusion) without intervention"],
  ["IIIa", "IIIa – Endoscopic / radiological / surgical intervention without general anaesthesia"],
  ["IIIb", "IIIb – Intervention under general anaesthesia"],
  ["IVa", "IVa – Life-threatening, ICU care, single-organ dysfunction"],
  ["IVb", "IVb – Life-threatening, ICU care, multi-organ dysfunction"],
  ["V", "V – Death"]
];
const ASGE_SEV = opt([["mild", "Mild"], ["moderate", "Moderate"], ["severe", "Severe"], ["fatal", "Fatal"]]);
function aigSuffix(cost, base) {  // AIG-AGREE modification (Katrevula et al., Endosc Int Open 2024)
  if (!(cost > 0) || !(base > 0)) return "";
  const x = cost / base;
  return x <= 1.5 ? "α" : x <= 5 ? "β" : x <= 20 ? "γ" : x <= 50 ? "δ" : "ε";
}

/* ---------- quality indicators ----------
   kind prop: den(p)->bool, num(p)->bool.  mean: den(p), val(p).  per1000: like prop x1000.
   t: [minimum, aspirational] in % for prop, raw units otherwise. src: where the target comes from. */
const isN = v => v !== "" && v != null && isFinite(v);
const f = (p, k) => p.f[k];
const hasAE = (p, re, minGrade) => (p.aes || []).some(a => re.test(a.type) && (!minGrade || gradeRank(a.agree) >= gradeRank(minGrade)));
function gradeRank(g) { return ["I", "II", "IIIa", "IIIb", "IVa", "IVb", "V"].indexOf(g); }
const ADR_SCOPE = { all: ["screening", "fit_positive", "surveillance", "diagnostic"], screening: ["screening", "fit_positive"] };
function adrElig(p, s) {
  return isN(p.age) && +p.age >= s.adrMinAge && ADR_SCOPE[s.adrScope].includes(f(p, "indication")) && f(p, "histology_pending") !== "yes"
    && (isN(f(p, "adenomas")) || !(+f(p, "polyps_removed") > 0));
}
const fuDone = p => p.fu30 && p.fu30.status && p.fu30.status !== "unreachable";

const QI = {
  colon: [
    { k: "volume", l: "Colonoscopies (period)", kind: "count", t: [100, 100], src: "Unit target (per endoscopist per year)" },
    { k: "adr", l: "Adenoma detection rate", kind: "prop", t: [35, 35], src: "ASGE/ACG 2024", den: (p, s) => adrElig(p, s), num: p => +f(p, "adenomas") > 0 },
    { k: "apc", l: "Adenomas per colonoscopy", kind: "mean", t: [0.6, 0.6], src: "ASGE/ACG 2024", den: (p, s) => adrElig(p, s), val: p => +f(p, "adenomas") || 0 },
    { k: "ssldr", l: "SSL detection rate", kind: "prop", t: [6, 6], src: "ASGE/ACG 2024", den: (p, s) => adrElig(p, s), num: p => +f(p, "ssl") > 0 },
    { k: "cade", l: "AI / CADe used (eligible colonoscopies)", kind: "prop", t: [null, null], src: "Track (no guideline target)", den: (p, s) => adrElig(p, s), num: p => f(p, "cade") === "yes" },
    { k: "cir", l: "Caecal intubation rate", kind: "prop", t: [95, 95], src: "ASGE/ACG 2024", den: p => ["yes", "no"].includes(f(p, "cecum_reached")), num: p => f(p, "cecum_reached") === "yes" },
    { k: "photo", l: "Caecal photo-documentation", kind: "prop", t: [95, 95], src: "Unit default", den: p => f(p, "cecum_reached") === "yes", num: p => f(p, "cecum_photo") === "yes" },
    { k: "prep", l: "Adequate bowel prep (BBPS ≥2 each segment)", kind: "prop", t: [90, 90], src: "ASGE/ACG 2024", den: p => isN(f(p, "bbps_right")) && isN(f(p, "bbps_transverse")) && isN(f(p, "bbps_left")), num: p => f(p, "bbps_right") >= 2 && f(p, "bbps_transverse") >= 2 && f(p, "bbps_left") >= 2 },
    { k: "wt", l: "Mean withdrawal time, normal exams (min)", kind: "mean", t: [8, 8], src: "ASGE/ACG 2024", den: p => f(p, "cecum_reached") === "yes" && !["therapeutic", "emergency"].includes(f(p, "indication")) && !(+f(p, "polyps_removed") > 0) && isN(f(p, "withdrawal_min")), val: p => +f(p, "withdrawal_min") },
    { k: "cold", l: "Cold snare for 3–9 mm polyps", kind: "ratio", t: [90, 90], src: "ASGE/ACG 2024", sumDen: p => +f(p, "polyps_3_9") || 0, sumNum: p => Math.min(+f(p, "cold_snare_3_9") || 0, +f(p, "polyps_3_9") || 0) },
    { k: "retr", l: "Polyp retrieval rate", kind: "ratio", t: [95, 95], src: "Unit default", sumDen: p => isN(f(p, "polyps_retrieved")) ? +f(p, "polyps_removed") || 0 : 0, sumNum: p => isN(f(p, "polyps_retrieved")) ? Math.min(+f(p, "polyps_retrieved"), +f(p, "polyps_removed") || 0) : 0 },
    { k: "perf", l: "Perforation (per 1000)", kind: "per1000", lower: 1, t: [1, 1], src: "ASGE/ACG 2024", den: () => true, num: p => hasAE(p, /Perforation/) },
    { k: "bleed", l: "Post-polypectomy bleeding needing treatment", kind: "prop", lower: 1, t: [1, 1], src: "ASGE/ACG 2024", den: p => +f(p, "polyps_removed") > 0, num: p => hasAE(p, /Bleeding/, "II") },
    { k: "pain", l: "Moderate/severe discomfort", kind: "prop", lower: 1, t: [10, 10], src: "BSG/JAG", den: p => isN(f(p, "comfort")), num: p => +f(p, "comfort") >= 4 },
    { k: "fu", l: "30-day follow-up completed", kind: "prop", t: [90, 90], src: "Unit default (AIG audit model)", den: p => daysSince(p.date) >= 30, num: p => fuDone(p) }
  ],
  egd: [
    { k: "volume", l: "EGDs (period)", kind: "count", t: [null, null], src: "" },
    { k: "time7", l: "Inspection time ≥7 min (first diagnostic EGD)", kind: "prop", t: [90, 90], src: "ESGE 2016 / ASGE-ACG 2025 – verify", den: p => f(p, "first_diagnostic") === "yes" && isN(f(p, "inspection_min")), num: p => +f(p, "inspection_min") >= 7 },
    { k: "photo", l: "Complete photo-documentation (≥8 landmarks)", kind: "prop", t: [90, 90], src: "ESGE 2016 – verify", den: p => f(p, "completed") === "yes", num: p => +f(p, "landmarks_n") >= 8 },
    { k: "complete", l: "Examination completed to D2", kind: "prop", t: [95, 95], src: "Unit default", den: p => ["yes", "no"].includes(f(p, "completed")), num: p => f(p, "completed") === "yes" },
    { k: "prague", l: "Prague C&M recorded when Barrett's seen", kind: "prop", t: [90, 90], src: "ESGE 2016 – verify", den: p => f(p, "barrett") === "yes", num: p => isN(f(p, "prague_c")) && isN(f(p, "prague_m")) },
    { k: "seattle", l: "Seattle-protocol biopsies in Barrett's", kind: "prop", t: [90, 90], src: "ESGE 2016 – verify", den: p => f(p, "barrett") === "yes", num: p => f(p, "seattle") === "yes" },
    { k: "la", l: "LA grade recorded in oesophagitis", kind: "prop", t: [90, 90], src: "ESGE 2016 – verify", den: p => f(p, "esophagitis") === "yes", num: p => !!f(p, "la_grade") },
    { k: "forrest", l: "Forrest class recorded in ulcer bleeding", kind: "prop", t: [90, 90], src: "Unit default – verify", den: p => f(p, "ulcer_bleed") === "yes", num: p => !!f(p, "forrest") },
    { k: "coeliac", l: "≥4 duodenal biopsies for suspected coeliac", kind: "prop", t: [90, 90], src: "ASGE-ACG 2025 – verify", den: p => f(p, "indication") === "coeliac", num: p => +f(p, "duo_biopsies") >= 4 },
    { k: "eoe", l: "≥6 oesophageal biopsies for suspected EoE", kind: "prop", t: [90, 90], src: "ASGE-ACG 2025 – verify", den: p => f(p, "indication") === "eoe", num: p => +f(p, "eso_biopsies") >= 6 },
    { k: "ae", l: "Adverse events (AGREE ≥ II)", kind: "prop", lower: 1, t: [null, null], src: "Track", den: () => true, num: p => (p.aes || []).some(a => gradeRank(a.agree) >= 1) },
    { k: "pain", l: "Moderate/severe discomfort", kind: "prop", lower: 1, t: [10, 10], src: "Unit default", den: p => isN(f(p, "comfort")), num: p => +f(p, "comfort") >= 4 },
    { k: "fu", l: "30-day follow-up completed", kind: "prop", t: [90, 90], src: "Unit default (AIG audit model)", den: p => daysSince(p.date) >= 30, num: p => fuDone(p) }
  ],
  ercp: [
    { k: "volume", l: "ERCPs (period)", kind: "count", t: [null, null], src: "" },
    { k: "indic", l: "Accepted indication documented", kind: "prop", t: [98, 98], src: "ASGE/ACG 2026 (priority)", den: () => true, num: p => f(p, "indication_ok") === "yes" },
    { k: "consent", l: "Consent incl. ERCP-specific risks documented", kind: "prop", t: [98, 98], src: "ASGE/ACG 2026", den: () => true, num: p => f(p, "consent") === "yes" },
    { k: "abx", l: "Prophylactic antibiotics when indicated", kind: "prop", t: [98, 98], src: "ASGE/ACG 2026", den: p => f(p, "antibiotic_indicated") === "yes", num: p => f(p, "antibiotic_given") === "yes" },
    { k: "cann", l: "Deep cannulation, native papilla", kind: "prop", t: [90, 90], src: "ASGE/ACG 2026 (priority)", den: p => f(p, "native_papilla") === "yes" && ["yes", "no"].includes(f(p, "deep_cannulation")), num: p => f(p, "deep_cannulation") === "yes" },
    { k: "rad", l: "Radiation exposure documented", kind: "prop", t: [98, 98], src: "ASGE/ACG 2026", den: () => true, num: p => f(p, "radiation_documented") === "yes" },
    { k: "stone", l: "CBD stone clearance, normal anatomy", kind: "prop", t: [90, 90], src: "ASGE/ACG 2026 (priority)", den: p => f(p, "stones") === "yes" && f(p, "normal_anatomy") !== "no", num: p => f(p, "stone_clearance") === "yes" },
    { k: "nsaid", l: "Rectal NSAID, intact papilla", kind: "prop", t: [90, 90], src: "ASGE/ACG 2026 (priority)", den: p => f(p, "native_papilla") === "yes", num: p => f(p, "nsaid") === "yes" },
    { k: "pdstent", l: "PD stent use documented in high-risk cases", kind: "prop", t: [98, 98], src: "ASGE/ACG 2026", den: p => f(p, "pep_high_risk") === "yes", num: p => ["yes", "no"].includes(f(p, "pd_stent")) },
    { k: "visit", l: "Unplanned hospital visit ≤30 days", kind: "prop", lower: 1, t: [15, 15], src: "ASGE/ACG 2026 (priority)", den: p => fuDone(p) || f(p, "fu_hospital_visit"), num: p => f(p, "fu_hospital_visit") === "yes" },
    { k: "reint", l: "Unplanned biliary intervention ≤30 days", kind: "prop", lower: 1, t: [15, 15], src: "ASGE/ACG 2026", den: p => fuDone(p) || f(p, "fu_biliary_intervention"), num: p => f(p, "fu_biliary_intervention") === "yes" },
    { k: "pep", l: "Post-ERCP pancreatitis rate", kind: "prop", lower: 1, t: [null, null], src: "Track (2026 target: tracked in ≥95%)", den: () => true, num: p => hasAE(p, /pancreatitis/i) },
    { k: "bleed", l: "Post-sphincterotomy bleeding", kind: "prop", lower: 1, t: [null, null], src: "Track", den: p => f(p, "sphincterotomy") === "yes", num: p => hasAE(p, /Bleeding/) },
    { k: "chol", l: "Cholangitis ≤30 days", kind: "prop", lower: 1, t: [null, null], src: "Track", den: () => true, num: p => hasAE(p, /Cholangitis/) },
    { k: "fu", l: "30-day outcome tracked", kind: "prop", t: [95, 95], src: "ASGE/ACG 2026", den: p => daysSince(p.date) >= 30, num: p => fuDone(p) }
  ],
  eus: [
    { k: "volume", l: "EUS procedures (period)", kind: "count", t: [null, null], src: "" },
    { k: "indic", l: "Appropriate indication documented", kind: "prop", t: [98, 98], src: "ACG/ASGE – verify", den: () => true, num: p => f(p, "indication_ok") === "yes" },
    { k: "tnm", l: "TNM stage documented in cancer staging", kind: "prop", t: [98, 98], src: "ACG/ASGE – verify", den: p => String(f(p, "indication")).startsWith("staging"), num: p => f(p, "tnm_documented") === "yes" },
    { k: "adequate", l: "Adequate sample rate (tissue acquisition)", kind: "prop", t: [85, 85], src: "ACG/ASGE – verify", den: p => ["fna", "fnb"].includes(f(p, "tissue_acq")) && ["yes", "no"].includes(f(p, "sample_adequate")), num: p => f(p, "sample_adequate") === "yes" },
    { k: "dxyield", l: "Diagnostic yield, solid pancreatic lesions", kind: "prop", t: [70, 85], src: "ACG/ASGE – verify", den: p => f(p, "indication") === "panc_solid" && ["fna", "fnb"].includes(f(p, "tissue_acq")) && f(p, "path_pending") !== "yes" && ["yes", "no"].includes(f(p, "diagnostic")), num: p => f(p, "diagnostic") === "yes" },
    { k: "techsucc", l: "Interventional EUS technical success", kind: "prop", t: [90, 90], src: "Unit default – verify vs ACG/ASGE 2025", den: p => ["yes", "no"].includes(f(p, "technical_success")), num: p => f(p, "technical_success") === "yes" },
    { k: "clinsucc", l: "Interventional EUS clinical success", kind: "prop", t: [null, null], src: "Track", den: p => ["yes", "no"].includes(f(p, "clinical_success")), num: p => f(p, "clinical_success") === "yes" },
    { k: "pancfna", l: "Pancreatitis after pancreatic FNA/FNB", kind: "prop", lower: 1, t: [2, 2], src: "Unit default – verify", den: p => /^panc/.test(f(p, "indication") || "") && ["fna", "fnb"].includes(f(p, "tissue_acq")), num: p => hasAE(p, /pancreatitis/i) },
    { k: "ae", l: "Adverse events (AGREE ≥ II)", kind: "prop", lower: 1, t: [null, null], src: "Track", den: () => true, num: p => (p.aes || []).some(a => gradeRank(a.agree) >= 1) },
    { k: "visit", l: "Unplanned hospital visit ≤30 days", kind: "prop", lower: 1, t: [null, null], src: "Track", den: p => fuDone(p) || f(p, "fu_hospital_visit"), num: p => f(p, "fu_hospital_visit") === "yes" },
    { k: "fu", l: "30-day follow-up completed", kind: "prop", t: [90, 90], src: "Unit default (AIG audit model)", den: p => daysSince(p.date) >= 30, num: p => fuDone(p) }
  ]
};

function daysSince(iso) { if (!iso) return 0; return Math.floor((Date.now() - new Date(iso + "T00:00:00").getTime()) / 864e5); }
