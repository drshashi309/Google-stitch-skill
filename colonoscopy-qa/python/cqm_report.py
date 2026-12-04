#!/usr/bin/env python3
"""
Colonoscopy Quality Monitor - batch report generator.

Reads a CSV export (CaptureIT HD / Excel / the web app's own export), computes the
colonoscopy quality indicators per endoscopist and for the whole unit, and writes:
  * an HTML report (KPIs, endoscopist comparison, funnel plots, one report card per endoscopist)
  * a CSV summary table (for Excel, SPSS, R, Stata ...)

Standard library only: runs on any computer with Python 3.8+. No installation needed.

Examples
  python cqm_report.py ../data/sample_data.csv
  python cqm_report.py export.csv --standard esge2017 --from 2026-01-01 --to 2026-12-31
  python cqm_report.py export.csv --unit "City Hospital GI Unit" --out report.html
  python cqm_report.py export.csv --targets my_targets.json      # custom targets
  python cqm_report.py export.csv --mapping my_mapping.json      # your own column names

The indicator definitions are the same as in the web app (webapp/index.html).
"""
import argparse
import csv
import datetime as dt
import html
import json
import math
import os
import re
import sys
from collections import OrderedDict

# --------------------------------------------------------------------------- schema
INDICATIONS = ["screening", "fit_positive", "surveillance", "diagnostic", "therapeutic", "emergency", "ibd"]
ADR_SCOPE = {"all": ["screening", "fit_positive", "surveillance", "diagnostic"], "screening": ["screening", "fit_positive"]}

# canonical field -> accepted (normalised) column names
ALIASES = {
    "id": ["procedureid", "procid", "studyid", "reportid", "reportno", "accessionno", "examid", "id", "srno", "serialno"],
    "date": ["date", "proceduredate", "examdate", "studydate", "dateofprocedure", "reportdate"],
    "endoscopist": ["endoscopist", "doctor", "operator", "performedby", "physician", "consultant", "endoscopistname", "doctorname"],
    "patient_id": ["patientid", "uhid", "mrn", "patientno", "regno", "registrationno", "hospitalno", "crno", "ipno", "opno"],
    "age": ["age", "ageyears", "patientage"],
    "sex": ["sex", "gender"],
    "indication": ["indication", "indications", "reason", "clinicalindication", "purpose"],
    "cade": ["cade", "ai", "aiused", "cadeused", "computeraided"],
    "cecum_reached": ["cecumreached", "caecumreached", "cecalintubation", "caecalintubation", "extent", "extentreached", "completed", "complete"],
    "cecum_photo": ["cecumphoto", "caecumphoto", "photodocumentation", "landmarkphoto", "appendicealorificephoto"],
    "bbps_right": ["bbpsright", "bbpsr", "rightbbps"],
    "bbps_transverse": ["bbpstransverse", "bbpst", "transversebbps"],
    "bbps_left": ["bbpsleft", "bbpsl", "leftbbps"],
    "bbps_total": ["bbpstotal", "bbps", "bostonscore", "bowelprepscore", "bbpsscore"],
    "withdrawal_min": ["withdrawalmin", "withdrawaltime", "withdrawal", "wt", "withdrawaltimemin"],
    "polyps_detected": ["polypsdetected", "polypsseen", "noofpolyps", "polypcount", "polyps", "numberofpolyps"],
    "polyps_removed": ["polypsremoved", "polypectomies", "noofpolypectomies", "resected"],
    "polyps_retrieved": ["polypsretrieved", "retrieved", "sentforhistology"],
    "histology_pending": ["histologypending", "hppending", "pending"],
    "adenomas": ["adenomas", "adenomacount", "noofadenomas", "numberofadenomas"],
    "ssl": ["ssl", "ssls", "sessileserrated", "sessileserratedlesions", "ssa", "ssp"],
    "advanced_adenoma": ["advancedadenoma", "advanced", "aa"],
    "cancer": ["cancer", "crc", "malignancy", "carcinoma", "cancerdetected"],
    "perforation": ["perforation", "perf"],
    "bleeding": ["bleeding", "bleed", "postpolypectomybleeding", "ppb"],
    "discomfort": ["discomfort", "comfort", "comfortscore", "gloucester", "painscore"],
    "notes": ["notes", "comments", "remarks", "impression"],
}
NUMERIC = {"age", "bbps_right", "bbps_transverse", "bbps_left", "bbps_total", "withdrawal_min", "polyps_detected",
           "polyps_removed", "polyps_retrieved", "adenomas", "ssl", "discomfort"}
YESNO = {"cade", "cecum_photo", "histology_pending", "advanced_adenoma", "cancer", "perforation", "bleeding"}

# key, label, unit, direction, kind
METRICS = [
    ("adr", "Adenoma detection rate (ADR)", "%", "hi", "prop"),
    ("apc", "Adenomas per colonoscopy (APC)", "", "hi", "mean"),
    ("ssldr", "Sessile serrated lesion detection rate", "%", "hi", "prop"),
    ("aadr", "Advanced adenoma detection rate", "%", "hi", "prop"),
    ("pdr", "Polyp detection rate (PDR)", "%", "hi", "prop"),
    ("cir", "Caecal intubation rate", "%", "hi", "prop"),
    ("photo", "Caecal photo-documentation", "%", "hi", "prop"),
    ("prep", "Adequate bowel preparation", "%", "hi", "prop"),
    ("wt", "Mean withdrawal time (normal exams)", " min", "hi", "mean"),
    ("wtpct", "Normal exams meeting withdrawal target", "%", "hi", "prop"),
    ("retr", "Polyp retrieval rate", "%", "hi", "prop"),
    ("perf", "Perforation rate", " /1000", "lo", "per1000"),
    ("bleed", "Post-polypectomy bleeding", "%", "lo", "prop"),
    ("pain", "Moderate/severe discomfort", "%", "lo", "prop"),
]
MK = {m[0]: m for m in METRICS}

# [minimum, aspirational]; None = no target. Check against source guidelines before formal use.
PRESETS = {
    "asge2024": {"name": "ASGE/ACG 2024 (USA)", "min_age": 45, "scope": "all", "t": {
        "adr": [35, 35], "apc": [0.6, 0.6], "ssldr": [6, 6], "aadr": [None, None], "pdr": [None, None], "cir": [95, 95],
        "photo": [95, 95], "prep": [90, 90], "wt": [8, 8], "wtpct": [90, 90], "retr": [95, 95], "perf": [1, 1],
        "bleed": [1, 1], "pain": [10, 10]}},
    "esge2017": {"name": "ESGE 2017 (Europe)", "min_age": 50, "scope": "all", "t": {
        "adr": [25, 25], "apc": [None, None], "ssldr": [None, None], "aadr": [None, None], "pdr": [None, None], "cir": [90, 90],
        "photo": [90, 90], "prep": [90, 90], "wt": [6, 6], "wtpct": [90, 90], "retr": [90, 90], "perf": [1, 1],
        "bleed": [1, 1], "pain": [10, 10]}},
    "bsg2016": {"name": "UK BSG/JAG 2016", "min_age": 50, "scope": "all", "t": {
        "adr": [15, 20], "apc": [None, None], "ssldr": [None, None], "aadr": [None, None], "pdr": [None, None], "cir": [90, 95],
        "photo": [90, 95], "prep": [90, 90], "wt": [6, 6], "wtpct": [90, 90], "retr": [90, 95], "perf": [1, 1],
        "bleed": [1, 1], "pain": [10, 10]}},
}


# --------------------------------------------------------------------------- parsing helpers
def norm(s):
    return re.sub(r"[^a-z0-9]", "", str(s or "").lower())


def to_num(v):
    s = str(v or "").strip()
    if not s:
        return None
    m = re.match(r"^(\d+):(\d{1,2})$", s)
    if m:
        return int(m.group(1)) + int(m.group(2)) / 60
    try:
        x = float(s.replace(",", "."))
        return x if math.isfinite(x) else None
    except ValueError:
        return None


def yn(v):
    s = norm(v)
    if s in ("y", "yes", "true", "1", "done", "present", "positive", "pos"):
        return "yes"
    if s in ("n", "no", "false", "0", "none", "absent", "negative", "neg", "nil"):
        return "no"
    return ""


def norm_sex(v):
    s = norm(v)
    return "M" if s.startswith("m") else "F" if s.startswith("f") else ""


def norm_ind(v):
    s = norm(v)
    if not s:
        return ""
    for k in INDICATIONS:
        if s == norm(k):
            return k
    if re.search(r"fit|fobt|occult", s): return "fit_positive"
    if re.search(r"surveil|followup|postpolyp|familyhist", s): return "surveillance"
    if "screen" in s: return "screening"
    if re.search(r"emerg|acute|inpatient", s): return "emergency"
    if re.search(r"ibd|colitis|crohn", s): return "ibd"
    if re.search(r"therap|emr|esd|dilat|stent|knownlesion|tattoo|polypectomy", s): return "therapeutic"
    return "diagnostic"


def norm_cecum(v):
    s = norm(v)
    if not s:
        return ""
    if re.search(r"exclu|obstruct|planned", s):
        return "excluded"
    if re.search(r"cec|caec|ileum|^ti$|terminal|complete|yes|^y$|true", s) and not re.search(r"incomplete|not", s):
        return "yes"
    return "no"


def parse_date(v, order="DMY"):
    s = str(v or "").strip()
    if not s:
        return None
    m = re.match(r"^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})", s)
    try:
        if m:
            return dt.date(int(m.group(1)), int(m.group(2)), int(m.group(3)))
        m = re.match(r"^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})", s)
        if m:
            a, b, y = int(m.group(1)), int(m.group(2)), int(m.group(3))
            y = y + 2000 if y < 100 else y
            if a > 12: d, mo = a, b
            elif b > 12: mo, d = a, b
            elif order == "MDY": mo, d = a, b
            else: d, mo = a, b
            return dt.date(y, mo, d)
        m = re.match(r"^(\d{1,2})[ -]([A-Za-z]{3})[A-Za-z]*[ -,]*(\d{2,4})", s)
        if m:
            mo = "janfebmaraprmayjunjulaugsepoctnovdec".find(m.group(2).lower()) // 3 + 1
            y = int(m.group(3)); y = y + 2000 if y < 100 else y
            if mo > 0:
                return dt.date(y, mo, int(m.group(1)))
    except ValueError:
        return None
    return None


def read_rows(path, mapping=None, date_order="DMY"):
    with open(path, newline="", encoding="utf-8-sig", errors="replace") as fh:
        sample = fh.read(4096); fh.seek(0)
        try:
            dialect = csv.Sniffer().sniff(sample, delimiters=",;\t")
        except csv.Error:
            dialect = csv.excel
        rd = csv.reader(fh, dialect)
        header = next(rd)
        hn = [norm(h) for h in header]
        col = {}
        used = set()
        for k, al in ALIASES.items():
            idx = -1
            if mapping and k in mapping and mapping[k] in header:
                idx = header.index(mapping[k])
            elif norm(k) in hn:
                idx = hn.index(norm(k))
            else:
                for i, h in enumerate(hn):
                    if h in al:
                        idx = i; break
                if idx < 0:
                    for i, h in enumerate(hn):
                        if any(len(a) > 3 and a in h for a in al):
                            idx = i; break
            if idx >= 0 and idx not in used:
                col[k] = idx; used.add(idx)
        rows, skipped = [], 0
        for n, cells in enumerate(rd):
            if not any(c.strip() for c in cells):
                continue
            get = lambda k: cells[col[k]] if k in col and col[k] < len(cells) else ""
            r = {"id": get("id").strip(), "endoscopist": get("endoscopist").strip(), "patient_id": get("patient_id").strip()}
            r["date"] = parse_date(get("date"), date_order)
            if not r["date"] or not r["endoscopist"]:
                skipped += 1
                continue
            r["sex"] = norm_sex(get("sex"))
            r["indication"] = norm_ind(get("indication"))
            r["cecum_reached"] = norm_cecum(get("cecum_reached"))
            for k in NUMERIC:
                r[k] = to_num(get(k))
            for k in YESNO:
                r[k] = yn(get(k))
            if (r["polyps_removed"] or 0) > 0 and r["adenomas"] is None and not r["histology_pending"]:
                r["histology_pending"] = "yes"
            if not r["id"]:
                r["id"] = "ROW%d" % (n + 2)
            rows.append(r)
    return rows, header, col, skipped


# --------------------------------------------------------------------------- statistics
def wilson(x, n, z=1.96):
    if not n:
        return (None, None)
    p = x / n
    d = 1 + z * z / n
    c = p + z * z / (2 * n)
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return ((c - h) / d, (c + h) / d)


def prop(x, n):
    return {"x": x, "n": n, "v": (x / n) if n else None, "ci": wilson(x, n)}


def mean(vals):
    n = len(vals)
    if not n:
        return {"x": 0, "n": 0, "v": None, "ci": (None, None)}
    m = sum(vals) / n
    sd = math.sqrt(sum((v - m) ** 2 for v in vals) / (n - 1)) if n > 1 else 0
    h = 1.96 * sd / math.sqrt(n)
    return {"x": sum(vals), "n": n, "v": m, "ci": (max(0, m - h), m + h)}


def adr_eligible(r, cfg):
    if r["age"] is None or r["age"] < cfg["min_age"]:
        return False
    if r["indication"] not in ADR_SCOPE[cfg["scope"]]:
        return False
    if r["histology_pending"] == "yes":
        return False
    if r["adenomas"] is None and (r["polyps_removed"] or 0) > 0:
        return False
    return True


def prep_adequate(r):
    segs = [r["bbps_right"], r["bbps_transverse"], r["bbps_left"]]
    if all(s is not None for s in segs):
        return all(s >= 2 for s in segs)
    if r["bbps_total"] is not None:
        return r["bbps_total"] >= 6
    return None


def normal_exam(r):
    return (r["cecum_reached"] == "yes" and r["indication"] not in ("therapeutic", "emergency")
            and not (r["polyps_removed"] or 0) and r["withdrawal_min"] is not None)


def compute(rows, cfg):
    t = cfg["t"]
    res = {"n": len(rows)}
    adr_rows = [r for r in rows if adr_eligible(r, cfg)]
    res["adr"] = prop(sum(1 for r in adr_rows if (r["adenomas"] or 0) > 0), len(adr_rows))
    res["apc"] = mean([r["adenomas"] or 0 for r in adr_rows])
    res["ssldr"] = prop(sum(1 for r in adr_rows if (r["ssl"] or 0) > 0), len(adr_rows))
    aa = [r for r in adr_rows if r["advanced_adenoma"]]
    res["aadr"] = prop(sum(1 for r in aa if r["advanced_adenoma"] == "yes"), len(aa))
    pd = [r for r in adr_rows if r["polyps_detected"] is not None or r["polyps_removed"] is not None]
    res["pdr"] = prop(sum(1 for r in pd if (r["polyps_detected"] if r["polyps_detected"] is not None else r["polyps_removed"]) > 0), len(pd))
    ci = [r for r in rows if r["cecum_reached"] in ("yes", "no")]
    res["cir"] = prop(sum(1 for r in ci if r["cecum_reached"] == "yes"), len(ci))
    ph = [r for r in rows if r["cecum_reached"] == "yes" and r["cecum_photo"]]
    res["photo"] = prop(sum(1 for r in ph if r["cecum_photo"] == "yes"), len(ph))
    pr = [p for p in (prep_adequate(r) for r in rows) if p is not None]
    res["prep"] = prop(sum(pr), len(pr))
    wts = [r["withdrawal_min"] for r in rows if normal_exam(r)]
    res["wt"] = mean(wts)
    wt_target = (t.get("wt") or [6])[0] or 6
    res["wtpct"] = prop(sum(1 for w in wts if w >= wt_target), len(wts))
    rr = [r for r in rows if (r["polyps_removed"] or 0) > 0 and r["polyps_retrieved"] is not None]
    rem = sum(r["polyps_removed"] for r in rr)
    ret = sum(min(r["polyps_retrieved"], r["polyps_removed"]) for r in rr)
    res["retr"] = prop(int(ret), int(rem))
    pf = [r for r in rows if r["perforation"]]
    p = prop(sum(1 for r in pf if r["perforation"] == "yes"), len(pf))
    res["perf"] = {"x": p["x"], "n": p["n"], "v": p["v"] * 1000 if p["v"] is not None else None,
                   "ci": tuple(c * 1000 if c is not None else None for c in p["ci"])}
    bl = [r for r in rows if (r["polyps_removed"] or 0) > 0 and r["bleeding"]]
    res["bleed"] = prop(sum(1 for r in bl if r["bleeding"] == "yes"), len(bl))
    pn = [r for r in rows if r["discomfort"] is not None]
    res["pain"] = prop(sum(1 for r in pn if r["discomfort"] >= 4), len(pn))
    return res


def scale(kind, v):
    return v * 100 if kind == "prop" else v


def status(key, r, cfg, use_min_n=True):
    _, _, _, d, kind = MK[key]
    tg = cfg["t"].get(key) or [None, None]
    if r["v"] is None:
        return "low"
    if use_min_n and r["n"] < cfg["min_n"] and key != "perf":
        return "low"
    if tg[0] is None:
        return "info"
    v, mn = scale(kind, r["v"]), tg[0]
    asp = tg[1] if tg[1] is not None else mn
    if d == "hi":
        return "green" if v >= asp else "amber" if v >= mn else "red"
    if v <= asp:
        return "green"
    if v <= mn:
        return "amber"
    if key in ("perf", "bleed") and r["ci"][0] is not None and scale(kind, r["ci"][0]) <= mn:
        return "watch"
    return "red"


LABEL = {"green": "Target met", "amber": "Minimum met", "red": "Below standard", "low": "Too few cases",
         "info": "No target", "watch": "Above target, not significant - monitor"}


def fmt(key, v):
    if v is None:
        return "-"
    _, _, u, _, kind = MK[key]
    if kind == "mean":
        return ("%.2f" % v) if key == "apc" else ("%.1f%s" % (v, u))
    if kind == "per1000":
        return "%.1f%s" % (v, u)
    return "%.1f%%" % (v * 100)


def target_text(key, cfg):
    _, _, u, d, kind = MK[key]
    tg = cfg["t"].get(key) or [None, None]
    if tg[0] is None:
        return "no target"
    f = (lambda x: "%g%%" % x) if kind == "prop" else (lambda x: "%g%s" % (x, u))
    sym = "&ge;" if d == "hi" else "&le;"
    if tg[1] is not None and tg[1] != tg[0]:
        return "%s%s (aspire %s%s)" % (sym, f(tg[0]), sym, f(tg[1]))
    return sym + f(tg[0])


# --------------------------------------------------------------------------- charts (inline SVG)
def funnel_svg(points, p0, key, title):
    """points: list of (name, n, v). p0: centre proportion."""
    if not points or p0 is None:
        return "<p>No data.</p>"
    W, H, L, R, T, B = 560, 320, 48, 14, 24, 40
    max_n = max([p[1] for p in points] + [50]) * 1.1

    def lim(n, z):
        se = math.sqrt(max(p0 * (1 - p0), 1e-6) / n)
        return p0 - z * se, p0 + z * se
    vals = [p[2] for p in points] + [p0]
    lo6, hi6 = lim(max_n / 6, 3.09)
    ymin, ymax = max(0, min(vals + [lo6]) - 0.05), min(1, max(vals + [hi6]) + 0.05)
    X = lambda n: L + n / max_n * (W - L - R)
    Y = lambda v: T + (1 - (v - ymin) / (ymax - ymin)) * (H - T - B)
    g = ['<text x="%d" y="14" font-weight="600">%s</text>' % (L, html.escape(title))]
    for i in range(6):
        v = ymin + (ymax - ymin) * i / 5
        g.append('<line x1="%d" x2="%d" y1="%.1f" y2="%.1f" stroke="#eef0f3"/><text x="%d" y="%.1f" text-anchor="end">%.0f%%</text>'
                 % (L, W - R, Y(v), Y(v), L - 6, Y(v) + 4, v * 100))
        n = max_n * i / 5
        g.append('<text x="%.1f" y="%d" text-anchor="middle">%d</text>' % (X(n), H - B + 16, n))
    g.append('<text x="%d" y="%d" text-anchor="middle">Eligible procedures (n)</text>' % ((L + W) // 2, H - 6))
    for z, col, dash in ((1.96, "#a76400", "5,4"), (3.09, "#b42318", "3,4")):
        for side in (0, 1):
            d = ""
            for k in range(1, 81):
                n = max(5, max_n * k / 80)
                v = min(ymax, max(ymin, lim(n, z)[side]))
                d += ("L" if d else "M") + "%.1f,%.1f" % (X(n), Y(v))
            g.append('<path d="%s" fill="none" stroke="%s" stroke-dasharray="%s"/>' % (d, col, dash))
    g.append('<line x1="%d" x2="%d" y1="%.1f" y2="%.1f" stroke="#0f5c8c" stroke-width="2"/>' % (L, W - R, Y(p0), Y(p0)))
    hi_better = MK[key][3] == "hi"
    for name, n, v in points:
        lo, hi = lim(n, 3.09)
        lo2, hi2 = lim(n, 1.96)
        if v < lo or v > hi:
            bad = (v < lo) if hi_better else (v > hi)
            col = "#b42318" if bad else "#1e8a4c"
        elif v < lo2 or v > hi2:
            col = "#a76400"
        else:
            col = "#0f5c8c"
        g.append('<circle cx="%.1f" cy="%.1f" r="6" fill="%s" fill-opacity=".85"><title>%s: %.1f%% (n=%d)</title></circle>'
                 '<text x="%.1f" y="%.1f">%s</text>' % (X(n), Y(v), col, html.escape(name), v * 100, n, X(n) + 9, Y(v) + 4, html.escape(name)))
    return '<svg viewBox="0 0 %d %d" width="100%%" style="max-width:620px">%s</svg>' % (W, H, "".join(g))


# --------------------------------------------------------------------------- report
CSS = """
body{font:14px/1.45 -apple-system,Segoe UI,Roboto,Arial,sans-serif;color:#1c2430;margin:24px;max-width:1200px}
h1{font-size:22px;margin:0 0 4px} h2{font-size:17px;margin:28px 0 8px;border-bottom:2px solid #0f5c8c;padding-bottom:4px}
table{border-collapse:collapse;width:100%;font-size:12.5px;margin:8px 0}
th,td{border-bottom:1px solid #dde3ea;padding:5px 7px;text-align:left} th{background:#f0f3f7} td.n,th.n{text-align:right}
.green{background:#e5f5ec}.amber,.watch{background:#fdf1dc}.red{background:#fde8e6}.low,.info{color:#6b7280}
.b{display:inline-block;padding:1px 7px;border-radius:10px;font-size:11px;font-weight:600}
.meta{color:#5b6675} .card{page-break-before:always} svg text{font:11px Arial,sans-serif;fill:#374151}
.box{border:1px solid #dde3ea;border-radius:6px;min-height:70px;margin:6px 0 14px}
@media print{body{margin:10mm}}
"""


def row_cells(res, cfg, keys):
    out = []
    for k in keys:
        st = status(k, res[k], cfg)
        out.append('<td class="n %s" title="%s">%s<br><small>n=%d</small></td>' % (st, LABEL[st], fmt(k, res[k]["v"]), res[k]["n"]))
    return "".join(out)


def build_report(rows, cfg, unit, period):
    keys = [m[0] for m in METRICS]
    names = sorted({r["endoscopist"] for r in rows})
    U = compute(rows, cfg)
    per = OrderedDict((n, compute([r for r in rows if r["endoscopist"] == n], cfg)) for n in names)
    h = ['<!DOCTYPE html><html><head><meta charset="utf-8"><title>Colonoscopy quality report</title><style>%s</style></head><body>' % CSS]
    h.append("<h1>Colonoscopy quality report</h1><div class='meta'>%s &middot; %s &middot; Standard: %s &middot; ADR age &ge;%d, scope: %s "
             "&middot; minimum cases for a judgement: %d &middot; generated %s</div>"
             % (html.escape(unit), period, cfg["name"], cfg["min_age"], cfg["scope"], cfg["min_n"], dt.date.today().isoformat()))
    # unit KPI table
    h.append("<h2>Whole unit (%d procedures)</h2><table><tr><th>Indicator</th><th class='n'>Value</th><th class='n'>95%% CI</th><th class='n'>n</th><th>Target</th><th>Status</th></tr>" % len(rows))
    for k in keys:
        r = U[k]; st = status(k, r, cfg)
        ci = "%s &ndash; %s" % (fmt(k, r["ci"][0]), fmt(k, r["ci"][1])) if r["v"] is not None and r["ci"][0] is not None else ""
        h.append("<tr><td>%s</td><td class='n'><b>%s</b></td><td class='n'>%s</td><td class='n'>%d</td><td>%s</td><td class='%s'>%s</td></tr>"
                 % (MK[k][1], fmt(k, r["v"]), ci, r["n"], target_text(k, cfg), st, LABEL[st]))
    h.append("</table>")
    # comparison
    h.append("<h2>Endoscopist comparison</h2><table><tr><th>Endoscopist</th><th class='n'>Procedures</th>%s</tr>"
             % "".join("<th class='n'>%s<br><small>%s</small></th>" % (MK[k][1].split(" (")[0], target_text(k, cfg)) for k in keys))
    for n, res in per.items():
        h.append("<tr><td>%s</td><td class='n'>%d</td>%s</tr>" % (html.escape(n), res["n"], row_cells(res, cfg, keys)))
    h.append("<tr style='font-weight:600'><td>Whole unit</td><td class='n'>%d</td>%s</tr></table>" % (U["n"], row_cells(U, cfg, keys)))
    # funnels
    h.append("<h2>Funnel plots (centre = unit average; dashed = 95%% and 99.8%% control limits)</h2><div style='display:flex;flex-wrap:wrap;gap:16px'>")
    for k in ("adr", "ssldr", "cir", "prep"):
        pts = [(n, res[k]["n"], res[k]["v"]) for n, res in per.items() if res[k]["n"] > 0]
        h.append("<div style='flex:1 1 520px'>%s</div>" % funnel_svg(pts, U[k]["v"], k, MK[k][1]))
    h.append("</div>")
    # report cards
    for n, res in per.items():
        reds = [MK[k][1] for k in keys if status(k, res[k], cfg) == "red"]
        h.append("<div class='card'><h2>Report card: %s</h2><div class='meta'>%s &middot; %s &middot; %d procedures &middot; CONFIDENTIAL</div>"
                 % (html.escape(n), html.escape(unit), period, res["n"]))
        h.append("<table><tr><th>Indicator</th><th class='n'>You</th><th class='n'>95% CI</th><th class='n'>n</th><th class='n'>Unit</th><th>Target</th><th>Status</th></tr>")
        for k in keys:
            r = res[k]; st = status(k, r, cfg)
            ci = "%s &ndash; %s" % (fmt(k, r["ci"][0]), fmt(k, r["ci"][1])) if r["v"] is not None and r["ci"][0] is not None else ""
            h.append("<tr><td>%s</td><td class='n'><b>%s</b></td><td class='n'>%s</td><td class='n'>%d</td><td class='n'>%s</td><td>%s</td><td class='%s'>%s</td></tr>"
                     % (MK[k][1], fmt(k, r["v"]), ci, r["n"], fmt(k, U[k]["v"]), target_text(k, cfg), st, LABEL[st]))
        h.append("</table><p><b>Summary:</b> %s</p>" % (
            ("Below standard: " + ", ".join(reds) + ". Agree an improvement plan and re-audit after 100 procedures or 3 months.")
            if reds else "All indicators with enough cases meet the minimum standard."))
        h.append("<b>Discussion and agreed actions</b><div class='box'></div><p class='meta'>Endoscopist ____________ &nbsp; Quality lead ____________ &nbsp; Date ________</p></div>")
    h.append("</body></html>")
    return "".join(h), U, per


def write_summary_csv(path, U, per, cfg):
    keys = [m[0] for m in METRICS]
    with open(path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["endoscopist", "procedures"] + sum([[k + "_value", k + "_ci_low", k + "_ci_high", k + "_n", k + "_status"] for k in keys], []))
        for name, res in list(per.items()) + [("WHOLE UNIT", U)]:
            row = [name, res["n"]]
            for k in keys:
                r = res[k]; kind = MK[k][4]
                sc = (lambda v: None if v is None else round(scale(kind, v), 3))
                row += [sc(r["v"]), sc(r["ci"][0]), sc(r["ci"][1]), r["n"], status(k, r, cfg)]
            w.writerow(row)


def main(argv=None):
    ap = argparse.ArgumentParser(description="Colonoscopy quality indicator report")
    ap.add_argument("csv", help="procedure export (CSV)")
    ap.add_argument("--standard", choices=sorted(PRESETS), default="asge2024")
    ap.add_argument("--targets", help="JSON file overriding targets, e.g. {\"adr\": [30, 35], \"min_age\": 50}")
    ap.add_argument("--mapping", help="JSON file: {\"date\": \"Exam Date\", \"endoscopist\": \"Doctor Name\", ...}")
    ap.add_argument("--from", dest="date_from"); ap.add_argument("--to", dest="date_to")
    ap.add_argument("--endoscopist", help="limit to one endoscopist")
    ap.add_argument("--cade", choices=["all", "yes", "no"], default="all")
    ap.add_argument("--date-order", choices=["DMY", "MDY"], default="DMY")
    ap.add_argument("--min-n", type=int, default=100, help="minimum cases for a judgement (default 100)")
    ap.add_argument("--unit", default="Endoscopy unit")
    ap.add_argument("--out", default="colonoscopy_quality_report.html")
    a = ap.parse_args(argv)

    p = PRESETS[a.standard]
    cfg = {"name": p["name"], "min_age": p["min_age"], "scope": p["scope"], "t": dict(p["t"]), "min_n": a.min_n}
    if a.targets:
        with open(a.targets, encoding="utf-8") as fh:
            over = json.load(fh)
        for k, v in over.items():
            if k in ("min_age", "scope", "min_n"):
                cfg[k] = v
            elif k in MK:
                cfg["t"][k] = v if isinstance(v, list) else [v, v]
        cfg["name"] += " + custom targets"
    mapping = None
    if a.mapping:
        with open(a.mapping, encoding="utf-8") as fh:
            mapping = json.load(fh)

    rows, header, col, skipped = read_rows(a.csv, mapping, a.date_order)
    print("Columns recognised:", ", ".join("%s<-'%s'" % (k, header[i]) for k, i in col.items()))
    missing = [k for k in ("date", "endoscopist", "age", "indication", "adenomas") if k not in col]
    if missing:
        print("WARNING: not found in file:", ", ".join(missing), "(use --mapping)")
    df = dt.date.fromisoformat(a.date_from) if a.date_from else None
    dtt = dt.date.fromisoformat(a.date_to) if a.date_to else None
    rows = [r for r in rows if (not df or r["date"] >= df) and (not dtt or r["date"] <= dtt)
            and (not a.endoscopist or r["endoscopist"] == a.endoscopist) and (a.cade == "all" or r["cade"] == a.cade)]
    if not rows:
        sys.exit("No procedures after filtering.")
    period = "%s to %s" % (min(r["date"] for r in rows), max(r["date"] for r in rows))
    pend = sum(1 for r in rows if r["histology_pending"] == "yes")
    report, U, per = build_report(rows, cfg, a.unit, period)
    with open(a.out, "w", encoding="utf-8") as fh:
        fh.write(report)
    summ = os.path.splitext(a.out)[0] + "_summary.csv"
    write_summary_csv(summ, U, per, cfg)
    print("%d procedures (%d skipped: no date/endoscopist; %d with histology pending, excluded from ADR)" % (len(rows), skipped, pend))
    print("Unit ADR %s (n=%d) | CIR %s | prep %s | WT %s" % (fmt("adr", U["adr"]["v"]), U["adr"]["n"], fmt("cir", U["cir"]["v"]),
                                                          fmt("prep", U["prep"]["v"]), fmt("wt", U["wt"]["v"])))
    print("Wrote", a.out, "and", summ)


if __name__ == "__main__":
    main()
