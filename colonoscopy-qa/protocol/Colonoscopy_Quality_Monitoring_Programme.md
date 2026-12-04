---
title: "Colonoscopy Quality Monitoring Programme"
subtitle: "Standard Operating Procedure, version 1.0"
date: "December 2026"
---

# 1. Purpose

This programme measures, reviews and improves the quality of colonoscopy in our practice. It uses indicators that are linked to the patient outcome that matters most: preventing colorectal cancer after colonoscopy (post-colonoscopy colorectal cancer, PCCRC).

It is designed in two phases:

* **Phase 1, individual practice (now):** one endoscopist monitors their own performance against national and international standards.
* **Phase 2, department (later):** the same tools and definitions are extended to all endoscopists and trainees in the unit, adding peer comparison, funnel plots, confidential feedback and a governance structure.

**Why it matters.** Detection performance differs several-fold between endoscopists. Each 1% increase in adenoma detection rate (ADR) is associated with about a 3% lower risk of interval cancer and about a 5% lower risk of fatal interval cancer (Corley, *NEJM* 2014). Endoscopists who raise their ADR lower their patients' risk of interval cancer and death (Kaminski, *Gastroenterology* 2017).

# 2. Scope

* **Included:** all diagnostic, screening, surveillance and therapeutic colonoscopies performed by participating endoscopists.
* **Excluded from detection indicators (still recorded):** emergency procedures, procedures to treat a known lesion, IBD assessment, and polyposis syndromes.
* **Excluded from all indicators:** flexible sigmoidoscopy.

# 3. Roles and responsibilities

| Role | Phase 1 | Phase 2 |
|---|---|---|
| **Programme lead** | You | Named consultant (quality lead) |
| **Data entry** | You or the endoscopy nurse/technician, from CaptureIT HD | Endoscopy unit data officer / nurse |
| **Histology linkage** | You, when pathology reports return | Data officer, weekly |
| **Analysis and reports** | Monthly, using the web app / Excel / Python tool | Quality lead, monthly; formal quarterly report |
| **Review** | Self-review plus annual peer discussion | Quarterly confidential one-to-one feedback; annual unit meeting |
| **Governance** | — | Report to the hospital quality / clinical governance committee |

# 4. The toolkit

All three tools use **the same data dictionary and the same indicator definitions**, so their results are identical.

| Tool | Best for | File |
|---|---|---|
| **Web app** (works offline in a browser) | Daily entry, dashboard, funnel plots, printable report cards, PCCRC log | `webapp/index.html` |
| **Excel workbook** | Staff who prefer Excel; sharing with the hospital audit office | `excel/Colonoscopy_QA_Audit.xlsx` |
| **Python report tool** | Large data sets, multi-centre work, research, automated monthly reports | `python/cqm_report.py` |

# 5. Indicators, definitions and targets

The programme uses **configurable targets**. Choose the standard that applies to you in Settings (ASGE/ACG 2024, ESGE 2017, UK BSG/JAG 2016, or custom/national). The default is ASGE/ACG 2024.

## 5.1 Priority indicators (always reviewed)

| Indicator | Definition | ASGE/ACG 2024 | ESGE 2017 | BSG/JAG 2016 |
|---|---|---|---|---|
| **Adenoma detection rate (ADR)** | Procedures with ≥1 histologically confirmed adenoma ÷ eligible procedures (age ≥45 (ASGE) or ≥50; screening, FIT-positive, surveillance or diagnostic; histology complete) | ≥35% | ≥25% | ≥15% (aspire ≥20%) |
| **Caecal intubation rate** | Caecum or terminal ileum reached, with photographs ÷ procedures (excluding obstruction, severe colitis, planned limited exam) | ≥95% | ≥90% | ≥90% (aspire ≥95%) |
| **Adequate bowel preparation** | Boston Bowel Preparation Scale (BBPS) ≥2 in every segment ÷ procedures scored | ≥90% | ≥90% | ≥90% |
| **Withdrawal time** | Mean withdrawal time in completed, non-therapeutic exams with no polypectomy | ≥8 min | ≥6 min | ≥6 min |
| **PCCRC** | Cancers diagnosed within 3 years of a colonoscopy that did not find them (WEO definition) | Measured | Measured | Measured |

## 5.2 Supporting indicators

| Indicator | Definition | Default target |
|---|---|---|
| Adenomas per colonoscopy (APC) | Total adenomas ÷ ADR-eligible procedures (detects "one-and-done" behaviour) | ≥0.6 (ASGE 2024) |
| Sessile serrated lesion detection rate | ADR-eligible procedures with ≥1 SSL | ≥6% (ASGE 2024) |
| Advanced adenoma detection rate | ≥1 adenoma ≥10 mm, villous or high-grade dysplasia | Monitor |
| Polyp detection rate and ADR/PDR ratio | Checks histology linkage and resection of non-neoplastic polyps | Monitor (ratio usually 0.5–0.7) |
| Caecal photo-documentation | Landmarks photographed when the caecum is reached | ≥95% |
| Polyp retrieval rate | Polyps retrieved ÷ polyps removed | ≥90–95% |
| Perforation | Per 1000 procedures, within 30 days | ≤1/1000 |
| Post-polypectomy bleeding | Needing intervention or admission ÷ procedures with polypectomy | ≤1% |
| Patient comfort | Gloucester score 4–5 (moderate/severe discomfort) | ≤10% |
| ADR with vs without AI (CADe) | Reported separately when CADe is used | Monitor for deskilling |

**Note on targets:** the figures above were entered from the published guidelines. Check them against the source documents and any national standard (for example your national gastroenterology society) before formal use. All targets can be edited in each tool.

# 6. Data collection workflow with CaptureIT HD

CaptureIT HD records images and the procedure report. The quality programme needs a small set of structured items for every colonoscopy (Appendix A).

**Step 1: during or right after the procedure.** Make sure these are recorded in the CaptureIT report, adding fields or a template phrase if needed:

* indication, using the standard categories
* extent reached and caecal landmark photographs (appendiceal orifice and ileocaecal valve, or terminal ileum)
* BBPS score for the right, transverse and left colon
* withdrawal time: start the timer at the caecum and stop it at the anus
* polyps seen, removed and retrieved, with size and morphology
* AI/CADe used (yes/no)
* patient comfort (Gloucester 1–5), recorded by the nurse
* any immediate complication

**Step 2: transfer to the quality tool, choosing one option:**

* **Option A (simplest):** enter each case in the web app's *Enter procedure* screen after the list (about 1 minute per case).
* **Option B (weekly batch):** if CaptureIT HD can export the patient/procedure list to Excel or CSV, export it weekly and import it in the web app (*Data & import*). The app recognises common column names and remembers your column matching. Re-importing is safe: existing procedure IDs are updated, not duplicated.
* **Option C (research/multi-centre):** run `cqm_report.py` on the exported CSV to produce the full HTML report and a summary CSV.

**Step 3: histology linkage, weekly.** When pathology reports return, open *Data & import → Histology pending*, then enter the number of adenomas, the number of SSLs and whether any advanced adenoma was found. Cases stay out of ADR until histology is complete, so pending results do not lower your ADR.

**Step 4: adverse events and late cancers.** Check for 30-day readmissions, bleeds and perforations. Log any colorectal cancer diagnosed within 3 years of a negative colonoscopy in the PCCRC log.

# 7. Analysis and statistical methods

* **Reporting period:** rolling 12 months, reviewed monthly and reported formally each quarter.
* **Minimum numbers:** an individual judgement needs at least 100 eligible procedures (configurable). With an ADR of 35%, 100 procedures give a 95% CI of about ±9 percentage points and 400 give about ±5. Below the minimum, results are shown in grey and are for information only.
* **Confidence intervals:** Wilson 95% intervals for proportions; mean ±1.96 SE for withdrawal time and APC.
* **Traffic-light rules:** green = aspirational target met; amber = minimum met; red = below minimum. For perforation and bleeding (rare events), red is shown only when the 95% CI lies entirely above the target. Otherwise the result is flagged amber as "monitor".
* **Phase 2 comparison:** use funnel plots (95% and 99.8% control limits around the unit average or the guideline minimum), not league tables. An endoscopist outside the 99.8% limit differs from the centre by more than chance.
* **Case mix:** ADR differs by sex, age and indication (FIT-positive > surveillance > screening). Review the indication and sex breakdown before drawing conclusions, and compare like with like.
* **AI/CADe:** report ADR with and without CADe separately.

# 8. Review and feedback cycle

| Frequency | Activity | Output |
|---|---|---|
| **Weekly** | Enter or import cases; complete histology; check adverse events | Up-to-date data |
| **Monthly** | Review the dashboard and trend chart (rolling 3-month line) | Note any red indicator |
| **Quarterly** | Print a report card for each endoscopist; hold a confidential one-to-one (Phase 2); review any PCCRC | Signed report card with agreed actions |
| **Annually** | Unit quality report: all indicators, funnel plots, PCCRC rate, adverse events, actions taken; re-check targets against current guidelines | Annual report to governance committee |

Feedback principles (Phase 2): confidential, supportive, focused on learning, and based on data the endoscopist has had a chance to check. Report cards are for professional development and are not published in ranked form.

# 9. Improvement pathway when a standard is not met

| Level | Trigger | Action |
|---|---|---|
| **1. Self-review** | One indicator red at a quarterly review | Check data quality (missing histology, wrong indication codes). Reflect and set a personal plan. |
| **2. Supported improvement** | Red on 2 consecutive quarters, or ADR below the minimum with ≥100 cases | Review withdrawal technique on recorded video. Apply detection-improving measures (below). Re-audit after 100 procedures or 3 months. |
| **3. Formal plan** | No improvement after Level 2, or outside the 99.8% funnel limit | Directly observed procedures by a trainer. Structured training (e.g. an endoscopist training programme). Consider temporary restriction of screening lists. Involve the clinical director. |

**Measures with evidence for improving detection:**

* withdrawal time of at least 8–9 minutes with a systematic fold-by-fold technique (an RCT showed higher ADR at 9 minutes than at 6)
* split-dose bowel preparation, with targeted patient education
* dynamic position changes
* a second look at the right colon, in forward view or retroflexion
* distal attachment devices (cap, Endocuff)
* water exchange
* high-definition equipment
* computer-aided detection (CADe), monitored for deskilling
* individual report cards and structured training

# 10. PCCRC review

For each PCCRC:

1. Confirm the diagnosis falls within 3 years of the index colonoscopy.
2. Review the index report, images, bowel prep, extent, withdrawal time, polyp management and surveillance advice.
3. Assign the most likely explanation using the WEO categories:
   * possible missed lesion, prior exam adequate
   * possible missed lesion, prior exam inadequate
   * detected but not resected
   * likely incomplete resection
   * deviation from the surveillance recommendation
   * likely new cancer
4. Record learning points and actions, and discuss them at the morbidity and mortality meeting (Phase 2).
5. Calculate the unit PCCRC rate each year: PCCRC ÷ (PCCRC + cancers detected at colonoscopy).

# 11. Data protection and governance

* Use hospital numbers (UHID) or study codes rather than patient names.
* Data in the web app stays on the local computer, in browser storage. Make a backup (JSON) at least weekly and keep backup files on a secure, access-controlled drive.
* Follow your hospital's data-protection and information-governance policy and national law. Register the programme as a clinical audit or quality-improvement project with the hospital.
* For publication or multi-centre research, obtain ethics/institutional review board approval and anonymise the data.

# 12. Phase 2: extending to the department

1. Agree the standard and targets at a unit meeting, and record the decision.
2. Name a quality lead and a data officer.
3. Add every endoscopist and trainee, using consistent names in CaptureIT and the tools.
4. Run a 3-month data-quality pilot: completeness of indication, BBPS, withdrawal time and histology linkage should each be ≥95%.
5. Start quarterly confidential report cards and the annual unit report with funnel plots.
6. Track trainees separately, focusing on caecal intubation and comfort first, then ADR.
7. Report annually to the hospital governance committee.
8. Once the programme is stable, consider joining a regional or national benchmarking registry.

# 13. Key references

1. Rex DK, Anderson JC, Butterly LF, et al. Quality indicators for colonoscopy. *Gastrointest Endosc / Am J Gastroenterol* 2024.
2. Kaminski MF, Thomas-Gibson S, Bugajski M, et al. Performance measures for lower gastrointestinal endoscopy: an ESGE quality improvement initiative. *Endoscopy / UEG J* 2017.
3. Rees CJ, Thomas Gibson S, Rutter MD, et al. UK key performance indicators and quality assurance standards for colonoscopy. *Gut* 2016.
4. Kaminski MF, Regula J, Kraszewska E, et al. Quality indicators for colonoscopy and the risk of interval cancer. *N Engl J Med* 2010.
5. Corley DA, Jensen CD, Marks AR, et al. Adenoma detection rate and risk of colorectal cancer and death. *N Engl J Med* 2014.
6. Kaminski MF, Wieszczy P, Rupinski M, et al. Increased rate of adenoma detection associates with reduced risk of colorectal cancer and death. *Gastroenterology* 2017.
7. Rutter MD, Beintaris I, Valori R, et al. World Endoscopy Organization consensus statements on post-colonoscopy and post-imaging colorectal cancer. *Gastroenterology* 2018.
8. Barclay RL, et al. Colonoscopic withdrawal times and adenoma detection during screening colonoscopy. *N Engl J Med* 2006.
9. Pohl H, et al. Incomplete polyp resection during colonoscopy: results of the CARE study. *Gastroenterology* 2013.
10. Budzyń K, et al. Endoscopist deskilling risk after exposure to artificial intelligence in colonoscopy. *Lancet Gastroenterol Hepatol* 2025.

*Verify citation details against the original publications before formal use.*

# Appendix A: Data dictionary

| Field | Values | Notes |
|---|---|---|
| id | text | Unique procedure / report number from CaptureIT |
| date | date | |
| endoscopist | text | Write the name the same way every time |
| patient_id | text | UHID / hospital number, not the patient's name |
| age | years | |
| sex | M / F | |
| indication | screening, fit_positive, surveillance, diagnostic, therapeutic, emergency, ibd | |
| cade | yes / no | AI detection used |
| cecum_reached | yes / no / excluded | Excluded = obstruction, severe colitis, planned limited exam |
| cecum_photo | yes / no | Landmarks photographed |
| bbps_right, bbps_transverse, bbps_left | 0–3 | Score after washing |
| bbps_total | 0–9 | Only if the segment scores are not recorded |
| withdrawal_min | minutes (or mm:ss in the web app) | Caecum to anus |
| polyps_detected / removed / retrieved | counts | |
| histology_pending | yes / no | |
| adenomas, ssl | counts | From pathology |
| advanced_adenoma | yes / no | ≥10 mm, villous component or high-grade dysplasia |
| cancer | yes / no | Cancer found at this colonoscopy |
| perforation, bleeding | yes / no | Within 30 days; bleeding needing intervention or admission |
| discomfort | 1–5 | Gloucester comfort score |
| notes | text | |

# Appendix B: Gloucester comfort score

1 = none, talking and comfortable throughout; 2 = minimal, 1–2 episodes of mild discomfort; 3 = mild, more than 2 episodes; 4 = moderate, significant discomfort with several episodes; 5 = severe, frequent discomfort with significant distress.

# Appendix C: Quarterly review checklist

- [ ] All cases from the quarter entered or imported
- [ ] Histology complete for all cases more than 3 weeks old
- [ ] Data-completeness check (indication, BBPS, withdrawal time) ≥95%
- [ ] Dashboard reviewed; red indicators noted
- [ ] Report card printed, discussed and signed (Phase 2: each endoscopist)
- [ ] Adverse events reviewed
- [ ] PCCRC log updated and cases reviewed
- [ ] Actions from the previous quarter reviewed
- [ ] Backup made and stored securely
