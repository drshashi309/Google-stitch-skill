# Colonoscopy Quality Monitoring Programme: toolkit

A complete, free, offline toolkit to monitor colonoscopy quality: first for one endoscopist (Phase 1), then for a whole department (Phase 2).
All tools share **one data dictionary and identical indicator definitions**. Targets can be switched between ASGE/ACG 2024, ESGE 2017, UK BSG/JAG 2016 or your own.

| Folder | What it is | How to use |
|---|---|---|
| `protocol/` | The programme SOP (Word, PDF, Markdown): indicators, targets, CaptureIT HD workflow, statistics, feedback cycle, improvement pathway, PCCRC review, governance, Phase 2 plan | Read first; adapt names/targets and adopt |
| `webapp/index.html` | Browser app: data entry, CSV import from CaptureIT/Excel, dashboard, funnel plots, trends, printable report cards, PCCRC log | Double-click to open in Chrome/Edge. Works offline. Data stays on the computer (back up weekly). Click **Load demo data** to explore |
| `excel/Colonoscopy_QA_Audit.xlsx` | Excel audit workbook (blank). `_DEMO` version has 720 sample cases | Paste or type data in *Data*; set dates on *Dashboard* |
| `python/cqm_report.py` | Batch report generator (standard library only) | `python cqm_report.py export.csv --standard asge2024 --unit "My Unit"` writes an HTML report and a summary CSV |
| `data/` | `template.csv` (column headings), `sample_data.csv` (synthetic demo), `sample_report.html` (example output) | |

## Getting data out of CaptureIT HD
These tools cannot connect to CaptureIT HD directly: CaptureIT runs on the endoscopy PC and keeps its data in its own files and database.
1. If CaptureIT can export the procedure list to Excel/CSV, save it as CSV and import it in the web app (*Data & import*). The app matches column names automatically and remembers your choices.
2. If CaptureIT only produces PDF/Word reports, enter cases in the web app's *Enter procedure* screen (about 1 minute per case), or send a de-identified sample report so a converter can be written.

## Demo data
All demo data is synthetic (randomly generated). It contains no real patients.
