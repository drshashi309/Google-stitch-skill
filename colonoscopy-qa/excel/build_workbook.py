#!/usr/bin/env python3
"""Builds the Excel audit workbook (blank template + demo version). Requires openpyxl.
   python build_workbook.py            -> Colonoscopy_QA_Audit.xlsx and Colonoscopy_QA_Audit_DEMO.xlsx
"""
import csv
import datetime as dt
import os
from openpyxl import Workbook
from openpyxl.chart import BarChart, LineChart, Reference
from openpyxl.formatting.rule import FormulaRule
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter as L
from openpyxl.worksheet.datavalidation import DataValidation

HERE = os.path.dirname(os.path.abspath(__file__))
NROWS = 3000  # data rows with formulas
LAST = NROWS + 1

BLUE = PatternFill("solid", fgColor="0F5C8C"); GREYF = PatternFill("solid", fgColor="EEF0F3")
GREEN = PatternFill("solid", fgColor="E5F5EC"); AMBER = PatternFill("solid", fgColor="FDF1DC"); RED = PatternFill("solid", fgColor="FDE8E6")
HELPF = PatternFill("solid", fgColor="F3F4F6"); INPUTF = PatternFill("solid", fgColor="FFFBE6")
WH = Font(color="FFFFFF", bold=True); B = Font(bold=True); thin = Side(style="thin", color="DDE3EA")

FIELDS = [
    ("id", "Procedure ID", 14), ("date", "Date", 11), ("endoscopist", "Endoscopist", 14), ("patient_id", "Patient ID / UHID", 13),
    ("age", "Age", 6), ("sex", "Sex (M/F)", 7), ("indication", "Indication", 13), ("cade", "CADe used", 8),
    ("cecum_reached", "Caecum reached", 10), ("cecum_photo", "Caecum photo", 9), ("bbps_right", "BBPS R", 7),
    ("bbps_transverse", "BBPS T", 7), ("bbps_left", "BBPS L", 7), ("bbps_total", "BBPS total", 7),
    ("withdrawal_min", "Withdrawal (min)", 10), ("polyps_detected", "Polyps seen", 8), ("polyps_removed", "Polyps removed", 8),
    ("polyps_retrieved", "Polyps retrieved", 8), ("histology_pending", "Histology pending", 9), ("adenomas", "Adenomas", 8),
    ("ssl", "SSLs", 6), ("advanced_adenoma", "Advanced adenoma", 9), ("cancer", "Cancer", 7), ("perforation", "Perforation", 9),
    ("bleeding", "PP bleed", 8), ("discomfort", "Comfort 1-5", 8), ("notes", "Notes", 20),
]
C = {k: L(i + 1) for i, (k, _, _) in enumerate(FIELDS)}

# Settings sheet layout
S_MINAGE, S_SCOPE, S_MINN, S_WT = "Settings!$B$4", "Settings!$B$5", "Settings!$B$6", "Settings!$C$18"
METRICS = [  # key, label, kind, dir, (min, asp) ASGE/ACG 2024 defaults, numerator helper, denominator helper
    ("adr", "Adenoma detection rate", "prop", "hi", (35, 35), "AdenPos", "ADRelig"),
    ("apc", "Adenomas per colonoscopy", "mean", "hi", (0.6, 0.6), "AdenN", "ADRelig"),
    ("ssldr", "SSL detection rate", "prop", "hi", (6, 6), "SSLpos", "ADRelig"),
    ("aadr", "Advanced adenoma detection rate", "prop", "hi", (None, None), "AApos", "AAelig"),
    ("pdr", "Polyp detection rate", "prop", "hi", (None, None), "PDRpos", "PDRelig"),
    ("cir", "Caecal intubation rate", "prop", "hi", (95, 95), "CIRok", "CIRelig"),
    ("photo", "Caecal photo-documentation", "prop", "hi", (95, 95), "PhotoOK", "PhotoElig"),
    ("prep", "Adequate bowel prep", "prop", "hi", (90, 90), "PrepOK", "PrepElig"),
    ("wt", "Mean withdrawal time (min)", "mean", "hi", (8, 8), "WTval", "WTelig"),
    ("retr", "Polyp retrieval rate", "prop", "hi", (95, 95), "Retrieved", "Removed"),
    ("perf", "Perforations per 1000", "per1000", "lo", (1, 1), "Perf", "PerfElig"),
    ("bleed", "Post-polypectomy bleeding", "prop", "lo", (1, 1), "Bleed", "BleedElig"),
    ("pain", "Moderate/severe discomfort", "prop", "lo", (10, 10), "Pain", "PainElig"),
]


def helpers():
    """Helper column formulas (row placeholder {r})."""
    c = {k: C[k] + "{r}" for k in C}
    A = c["id"]; dte = c["date"]
    ind = c["indication"]
    h = [
        ("ADRelig", f'IF(AND(ISNUMBER({c["age"]}),N({c["age"]})>={S_MINAGE},OR({ind}="screening",{ind}="fit_positive",AND({S_SCOPE}="all",OR({ind}="surveillance",{ind}="diagnostic"))),{c["histology_pending"]}<>"yes",OR(ISNUMBER({c["adenomas"]}),N({c["polyps_removed"]})=0)),1,0)'),
        ("AdenPos", 'IF(AND({ADRelig}=1,N(%s)>0),1,0)' % c["adenomas"]),
        ("AdenN", 'IF({ADRelig}=1,N(%s),0)' % c["adenomas"]),
        ("SSLpos", 'IF(AND({ADRelig}=1,N(%s)>0),1,0)' % c["ssl"]),
        ("AAelig", 'IF(AND({ADRelig}=1,%s<>""),1,0)' % c["advanced_adenoma"]),
        ("AApos", 'IF(AND({AAelig}=1,%s="yes"),1,0)' % c["advanced_adenoma"]),
        ("PDRelig", 'IF(AND({ADRelig}=1,OR(ISNUMBER(%s),ISNUMBER(%s))),1,0)' % (c["polyps_detected"], c["polyps_removed"])),
        ("PDRpos", 'IF(AND({PDRelig}=1,IF(ISNUMBER(%s),%s,N(%s))>0),1,0)' % (c["polyps_detected"], c["polyps_detected"], c["polyps_removed"])),
        ("CIRelig", 'IF(OR(%s="yes",%s="no"),1,0)' % (c["cecum_reached"], c["cecum_reached"])),
        ("CIRok", 'IF(%s="yes",1,0)' % c["cecum_reached"]),
        ("PhotoElig", 'IF(AND(%s="yes",%s<>""),1,0)' % (c["cecum_reached"], c["cecum_photo"])),
        ("PhotoOK", 'IF(AND({PhotoElig}=1,%s="yes"),1,0)' % c["cecum_photo"]),
        ("PrepElig", 'IF(OR(AND(ISNUMBER(%s),ISNUMBER(%s),ISNUMBER(%s)),ISNUMBER(%s)),1,0)' % (c["bbps_right"], c["bbps_transverse"], c["bbps_left"], c["bbps_total"])),
        ("PrepOK", 'IF(AND(ISNUMBER(%s),ISNUMBER(%s),ISNUMBER(%s)),IF(AND(%s>=2,%s>=2,%s>=2),1,0),IF(ISNUMBER(%s),IF(%s>=6,1,0),0))'
         % (c["bbps_right"], c["bbps_transverse"], c["bbps_left"], c["bbps_right"], c["bbps_transverse"], c["bbps_left"], c["bbps_total"], c["bbps_total"])),
        ("WTelig", 'IF(AND(%s="yes",%s<>"therapeutic",%s<>"emergency",N(%s)=0,ISNUMBER(%s)),1,0)' % (c["cecum_reached"], ind, ind, c["polyps_removed"], c["withdrawal_min"])),
        ("WTval", 'IF({WTelig}=1,%s,0)' % c["withdrawal_min"]),
        ("WTok", 'IF(AND({WTelig}=1,N(%s)>=%s),1,0)' % (c["withdrawal_min"], S_WT)),
        ("Removed", 'IF(AND(N(%s)>0,ISNUMBER(%s)),%s,0)' % (c["polyps_removed"], c["polyps_retrieved"], c["polyps_removed"])),
        ("Retrieved", 'IF({Removed}>0,MIN(N(%s),{Removed}),0)' % c["polyps_retrieved"]),
        ("PerfElig", 'IF(%s<>"",1,0)' % c["perforation"]),
        ("Perf", 'IF(%s="yes",1,0)' % c["perforation"]),
        ("BleedElig", 'IF(AND(N(%s)>0,%s<>""),1,0)' % (c["polyps_removed"], c["bleeding"])),
        ("Bleed", 'IF(AND({BleedElig}=1,%s="yes"),1,0)' % c["bleeding"]),
        ("PainElig", 'IF(ISNUMBER(%s),1,0)' % c["discomfort"]),
        ("Pain", 'IF(AND({PainElig}=1,N(%s)>=4),1,0)' % c["discomfort"]),
    ]
    start = len(FIELDS) + 1
    col = {name: L(start + i) for i, (name, _) in enumerate(h)}
    out = []
    for name, f in h:
        for n2, cl in col.items():
            f = f.replace("{" + n2 + "}", cl + "{r}")
        out.append((name, col[name], '=IF(%s="","",%s)' % (A, f)))
    return out, col


def style_header(ws, row, ncols, fill=BLUE, font=WH):
    for i in range(1, ncols + 1):
        c = ws.cell(row=row, column=i); c.fill = fill; c.font = font
        c.alignment = Alignment(wrap_text=True, vertical="center")


def build(path, demo_rows=None):
    wb = Workbook()
    # ---------------- Read me
    rm = wb.active; rm.title = "Read me"
    lines = [
        ("Colonoscopy Quality Audit Workbook", B),
        ("", None),
        ("1. Settings sheet: enter your unit name and endoscopist names, and check the targets (ASGE/ACG 2024 values are pre-filled; ESGE/BSG values are listed alongside).", None),
        ("2. Data sheet: one row per colonoscopy (yellow columns). Paste from a CaptureIT HD / Excel export, or type. Use the drop-down values exactly (yes/no, screening, fit_positive ...).", None),
        ("   Dates must be real Excel dates. Withdrawal time in decimal minutes (8.5 = 8 min 30 s). Leave Adenomas blank and Histology pending = yes until pathology returns.", None),
        ("   Grey columns on the right are automatic calculations - do not type in them. Formulas are pre-filled for %d rows." % NROWS, None),
        ("3. Dashboard sheet: set From / To dates. Indicators per endoscopist and for the whole unit update automatically, coloured green / amber / red against the targets (grey = too few cases).", None),
        ("4. Trend sheet: monthly ADR, caecal intubation and bowel prep for the whole unit, starting at the Dashboard From date.", None),
        ("", None),
        ("Definitions (same as the web app and the Python report):", B),
        ("ADR = procedures with >=1 adenoma / procedures in patients >= minimum age, indication screening, FIT+, surveillance or diagnostic (or screening + FIT+ only), histology complete.", None),
        ("APC = adenomas / ADR-eligible procedures. SSLDR = >=1 sessile serrated lesion / ADR-eligible procedures.", None),
        ("Caecal intubation = caecum reached / procedures marked yes or no (mark 'excluded' for obstruction, severe colitis, planned limited exam).", None),
        ("Adequate prep = BBPS >=2 in every segment (or total >=6 if only total recorded). Withdrawal time = completed, non-therapeutic exams with no polypectomy.", None),
        ("Retrieval = polyps retrieved / removed. Bleeding = bleeds needing intervention or admission / procedures with polypectomy. Discomfort = Gloucester 4-5.", None),
        ("", None),
        ("Targets are entered from published guidelines; verify against the source documents and your national standard before formal use.", Font(italic=True, color="A76400")),
        ("Use hospital numbers or study codes, not names. Keep this file on a secure, access-controlled drive.", Font(italic=True)),
    ]
    for i, (t, f) in enumerate(lines, 1):
        c = rm.cell(row=i, column=1, value=t)
        if f: c.font = f
    rm["A1"].font = Font(bold=True, size=16, color="0F5C8C"); rm.column_dimensions["A"].width = 160

    # ---------------- Settings
    st = wb.create_sheet("Settings")
    st["A1"] = "Settings"; st["A1"].font = Font(bold=True, size=14, color="0F5C8C")
    st["A3"], st["B3"] = "Unit name", "Demo Endoscopy Unit" if demo_rows else "My Endoscopy Unit"
    st["A4"], st["B4"] = "ADR minimum age", 45
    st["A5"], st["B5"] = "ADR scope (all / screening)", "all"
    st["A6"], st["B6"] = "Minimum cases for a judgement", 100
    for r in (3, 4, 5, 6): st["B%d" % r].fill = INPUTF
    dv = DataValidation(type="list", formula1='"all,screening"', allow_blank=False); st.add_data_validation(dv); dv.add("B5")
    st["A8"] = "Indicator targets (yellow cells editable). For % indicators enter percentages, e.g. 35 = 35%."; st["A8"].font = B
    hdr = ["Indicator", "Direction", "Minimum", "Aspirational", "ESGE 2017 min", "BSG/JAG 2016 min / asp"]
    for i, h in enumerate(hdr, 1): st.cell(row=9, column=i, value=h)
    style_header(st, 9, len(hdr))
    other = {"adr": ("25", "15 / 20"), "apc": ("-", "-"), "ssldr": ("-", "-"), "aadr": ("-", "-"), "pdr": ("-", "-"), "cir": ("90", "90 / 95"),
             "photo": ("-", "-"), "prep": ("90", "90"), "wt": ("6", "6"), "retr": ("90", "90 / 95"), "perf": ("-", "<1"), "bleed": ("-", "<1"), "pain": ("-", "10")}
    trow = {}
    for i, (k, lab, kind, d, (mn, asp), _, _) in enumerate(METRICS):
        r = 10 + i; trow[k] = r
        st.cell(row=r, column=1, value=lab); st.cell(row=r, column=2, value="higher is better" if d == "hi" else "lower is better")
        st.cell(row=r, column=3, value=mn).fill = INPUTF; st.cell(row=r, column=4, value=asp).fill = INPUTF
        st.cell(row=r, column=5, value=other[k][0]); st.cell(row=r, column=6, value=other[k][1])
    assert trow["wt"] == 18  # S_WT refers to C18
    st["A25"] = "Endoscopists (one per row, exactly as written in the Data sheet)"; st["A25"].font = B
    names = sorted({r["endoscopist"] for r in demo_rows}) if demo_rows else ["Dr A (you)"]
    for i in range(12):
        c = st.cell(row=26 + i, column=1, value=names[i] if i < len(names) else None); c.fill = INPUTF
    for col, w in zip("ABCDEF", (34, 18, 11, 13, 14, 20)): st.column_dimensions[col].width = w

    # ---------------- Data
    ds = wb.create_sheet("Data")
    hcols, hmap = helpers()
    for i, (k, lab, w) in enumerate(FIELDS, 1):
        ds.cell(row=1, column=i, value=lab); ds.column_dimensions[L(i)].width = w
    for name, cl, _ in hcols:
        ds[cl + "1"] = name; ds.column_dimensions[cl].width = 8
    style_header(ds, 1, len(FIELDS))
    for name, cl, _ in hcols:
        ds[cl + "1"].fill = PatternFill("solid", fgColor="6B7280"); ds[cl + "1"].font = WH
    ds.row_dimensions[1].height = 42; ds.freeze_panes = "D2"
    lists = {"sex": '"M,F"', "indication": '"screening,fit_positive,surveillance,diagnostic,therapeutic,emergency,ibd"',
             "cecum_reached": '"yes,no,excluded"'}
    for k in ("cade", "cecum_photo", "histology_pending", "advanced_adenoma", "cancer", "perforation", "bleeding"):
        lists[k] = '"yes,no"'
    for k, f in lists.items():
        v = DataValidation(type="list", formula1=f, allow_blank=True); ds.add_data_validation(v); v.add("%s2:%s%d" % (C[k], C[k], LAST))
    rows = demo_rows or []
    for r in range(2, LAST + 1):
        if r - 2 < len(rows):
            rec = rows[r - 2]
            for i, (k, _, _) in enumerate(FIELDS, 1):
                v = rec.get(k, "")
                if v == "" or v is None: continue
                if k == "date": v = dt.date.fromisoformat(v)
                elif k in ("age", "bbps_right", "bbps_transverse", "bbps_left", "bbps_total", "withdrawal_min", "polyps_detected",
                           "polyps_removed", "polyps_retrieved", "adenomas", "ssl", "discomfort"):
                    v = float(v); v = int(v) if v.is_integer() else v
                ds.cell(row=r, column=i, value=v)
        ds["%s%d" % (C["date"], r)].number_format = "yyyy-mm-dd"
        for name, cl, f in hcols:
            cell = ds["%s%d" % (cl, r)]; cell.value = f.replace("{r}", str(r)); cell.fill = HELPF

    # ---------------- Dashboard
    db = wb.create_sheet("Dashboard", 1)
    db["A1"] = "=\"Colonoscopy quality dashboard - \"&Settings!B3"; db["A1"].font = Font(bold=True, size=14, color="0F5C8C")
    db["A3"], db["A4"] = "From", "To"
    today = dt.date.today()
    db["B3"] = dt.date(today.year - 1, today.month, 1) if not demo_rows else dt.date.fromisoformat(min(r["date"] for r in demo_rows))
    db["B4"] = today if not demo_rows else dt.date.fromisoformat(max(r["date"] for r in demo_rows))
    for c in ("B3", "B4"): db[c].number_format = "yyyy-mm-dd"; db[c].fill = INPUTF
    db["D3"] = "Green = aspirational target met · Amber = minimum met · Red = below minimum · Grey text = fewer cases than the minimum for a judgement"
    db["D4"] = "ADR 95% CI uses the Wilson method. Each value has its denominator (n) in the next column."
    HR = 6
    heads = ["Endoscopist", "Procedures"]
    for k, lab, *_ in METRICS:
        heads += [lab, "n"]
        if k == "adr": heads += ["ADR 95% CI low", "ADR 95% CI high"]
    for i, h in enumerate(heads, 1): db.cell(row=HR, column=i, value=h)
    style_header(db, HR, len(heads)); db.row_dimensions[HR].height = 48
    D = lambda col: "Data!$%s$2:$%s$%d" % (col, col, LAST)
    first = HR + 1; nrows = 12
    unit_row = first + nrows
    for j in range(nrows + 1):
        r = first + j
        if j < nrows:
            db.cell(row=r, column=1, value="=IF(Settings!A%d=\"\",\"\",Settings!A%d)" % (26 + j, 26 + j))
            crit = "$A%d" % r
        else:
            db.cell(row=r, column=1, value="Whole unit").font = B
            crit = '"*"'
        base = "%s,%s,%s,\">=\"&$B$3,%s,\"<=\"&$B$4" % (D(C["endoscopist"]), crit, D(C["date"]), D(C["date"]))
        guard = 'IF($A%d="","",' % r
        db.cell(row=r, column=2, value="=%sCOUNTIFS(%s))" % (guard, base))
        col = 3
        for k, lab, kind, d, _, num, den in METRICS:
            N_ = "SUMIFS(%s,%s)" % (D(hmap[den]), base); X_ = "SUMIFS(%s,%s)" % (D(hmap[num]), base)
            mult = "*1000" if kind == "per1000" else ""
            v = db.cell(row=r, column=col, value="=%sIF(%s=0,\"\",%s/%s%s))" % (guard, N_, X_, N_, mult))
            v.number_format = "0.0%" if kind == "prop" else "0.00" if k == "apc" else "0.0"
            db.cell(row=r, column=col + 1, value="=%s%s)" % (guard, N_))
            vc, nc = L(col), L(col + 1)
            t = trow[k]
            scale = "*100" if kind == "prop" else ""
            val = "%s%d%s" % (vc, r, scale); mn = "Settings!$C$%d" % t
            asp = "IF(Settings!$D$%d=\"\",Settings!$C$%d,Settings!$D$%d)" % (t, t, t)
            enough = "%s%d>=%s" % (nc, r, S_MINN) if k != "perf" else "TRUE"
            ok = "AND(ISNUMBER(%s%d),%s<>\"\",%s)" % (vc, r, mn, enough)
            rng = "%s%d" % (vc, r)
            if d == "hi":
                rules = [(GREEN, "AND(%s,%s>=%s)" % (ok, val, asp)), (AMBER, "AND(%s,%s>=%s)" % (ok, val, mn)), (RED, "AND(%s,%s<%s)" % (ok, val, mn))]
            else:
                rules = [(GREEN, "AND(%s,%s<=%s)" % (ok, val, asp)), (AMBER, "AND(%s,%s<=%s)" % (ok, val, mn)), (RED, "AND(%s,%s>%s)" % (ok, val, mn))]
            for fill, f in rules:
                db.conditional_formatting.add(rng, FormulaRule(formula=[f], fill=fill, stopIfTrue=True))
            db.conditional_formatting.add(rng, FormulaRule(formula=["AND(ISNUMBER(%s%d),NOT(%s))" % (vc, r, enough)], font=Font(color="9CA3AF"), stopIfTrue=True))
            col += 2
            if k == "adr":
                p, n = "%s%d" % (vc, r), "%s%d" % (nc, r)
                z = "1.96"
                lo = "=IF(OR(%s=\"\",N(%s)=0),\"\",(%s+%s^2/(2*%s)-%s*SQRT(%s*(1-%s)/%s+%s^2/(4*%s^2)))/(1+%s^2/%s))" % (p, n, p, z, n, z, p, p, n, z, n, z, n)
                hi = lo.replace("-%s*SQRT" % z, "+%s*SQRT" % z)
                db.cell(row=r, column=col, value=lo).number_format = "0.0%"
                db.cell(row=r, column=col + 1, value=hi).number_format = "0.0%"
                col += 2
    for r in range(first, unit_row + 1):
        for cidx in range(1, len(heads) + 1):
            db.cell(row=r, column=cidx).border = Border(bottom=thin)
    for cidx in range(1, len(heads) + 1):
        db.cell(row=unit_row, column=cidx).font = B
    db.column_dimensions["A"].width = 18; db.column_dimensions["B"].width = 10
    for cidx in range(3, len(heads) + 1):
        db.column_dimensions[L(cidx)].width = 11 if db.cell(row=HR, column=cidx).value != "n" else 6
    db.freeze_panes = "C%d" % first
    # Target row
    tr = unit_row + 2
    db.cell(row=tr, column=1, value="Minimum target").font = Font(italic=True)
    col = 3
    for k, lab, kind, *_ in METRICS:
        db.cell(row=tr, column=col, value="=IF(Settings!C%d=\"\",\"-\",Settings!C%d%s)" % (trow[k], trow[k], "/100" if kind == "prop" else "")).number_format = \
            "0.0%" if kind == "prop" else "0.0"
        col += 4 if k == "adr" else 2
    ch = BarChart(); ch.title = "ADR by endoscopist"; ch.y_axis.title = "ADR"; ch.y_axis.numFmt = "0%"; ch.height = 7.5; ch.width = 16
    ch.add_data(Reference(db, min_col=3, min_row=HR, max_row=unit_row), titles_from_data=True)
    ch.set_categories(Reference(db, min_col=1, min_row=first, max_row=unit_row)); ch.legend = None
    db.add_chart(ch, "A%d" % (tr + 3))

    # ---------------- Trend
    tw = wb.create_sheet("Trend", 2)
    tw["A1"] = "Monthly trend - whole unit (12 months from Dashboard 'From' date)"; tw["A1"].font = Font(bold=True, size=13, color="0F5C8C")
    th = ["Month start", "Month end", "Procedures", "ADR", "ADR n", "Caecal intubation", "Bowel prep adequate", "Mean withdrawal (min)"]
    for i, h in enumerate(th, 1): tw.cell(row=3, column=i, value=h)
    style_header(tw, 3, len(th))
    for i in range(12):
        r = 4 + i
        tw.cell(row=r, column=1, value="=DATE(YEAR(Dashboard!$B$3),MONTH(Dashboard!$B$3)+%d,1)" % i).number_format = "mmm yyyy"
        tw.cell(row=r, column=2, value="=EOMONTH(A%d,0)" % r).number_format = "yyyy-mm-dd"
        b = "%s,\">=\"&$A%d,%s,\"<=\"&$B%d" % (D(C["date"]), r, D(C["date"]), r)
        tw.cell(row=r, column=3, value="=COUNTIFS(%s)" % b)
        def ratio(num, den, fmt):
            return "=IF(SUMIFS(%s,%s)=0,NA(),SUMIFS(%s,%s)/SUMIFS(%s,%s))" % (D(hmap[den]), b, D(hmap[num]), b, D(hmap[den]), b)
        tw.cell(row=r, column=4, value=ratio("AdenPos", "ADRelig", 0)).number_format = "0.0%"
        tw.cell(row=r, column=5, value="=SUMIFS(%s,%s)" % (D(hmap["ADRelig"]), b))
        tw.cell(row=r, column=6, value=ratio("CIRok", "CIRelig", 0)).number_format = "0.0%"
        tw.cell(row=r, column=7, value=ratio("PrepOK", "PrepElig", 0)).number_format = "0.0%"
        tw.cell(row=r, column=8, value=ratio("WTval", "WTelig", 0)).number_format = "0.0"
    for col, w in zip("ABCDEFGH", (12, 12, 11, 9, 8, 14, 14, 14)): tw.column_dimensions[col].width = w
    lc = LineChart(); lc.title = "Monthly ADR (whole unit)"; lc.y_axis.numFmt = "0%"; lc.height = 7.5; lc.width = 16
    lc.add_data(Reference(tw, min_col=4, min_row=3, max_row=15), titles_from_data=True)
    lc.set_categories(Reference(tw, min_col=1, min_row=4, max_row=15)); lc.legend = None
    tw.add_chart(lc, "A18")
    wb.save(path)
    print("wrote", path)


if __name__ == "__main__":
    build(os.path.join(HERE, "Colonoscopy_QA_Audit.xlsx"))
    sample = os.path.join(HERE, "..", "data", "sample_data.csv")
    with open(sample, encoding="utf-8-sig") as fh:
        demo = list(csv.DictReader(fh))
    build(os.path.join(HERE, "Colonoscopy_QA_Audit_DEMO.xlsx"), demo)
