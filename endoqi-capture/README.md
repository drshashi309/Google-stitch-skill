# EndoQI Capture

An offline, browser-based endoscopy **image/video capture + structured reporting + quality-monitoring** app for
colonoscopy, EGD (upper GI endoscopy), ERCP and EUS. Original software, designed around published quality standards
and the AIG Hyderabad adverse-event audit method. It is **not** affiliated with, or a copy of, any commercial capture
product.

> **Not a certified medical device.** It has no CDSCO/CE/FDA clearance. Use it as a personal audit and documentation
> aid alongside your hospital's approved systems. Check local data-protection rules (e.g. DPDP Act 2023) before
> storing patient identifiers. Exports use UHID only, not patient names.

## Start it
1. Install Python 3 (python.org), if it is not already installed.
2. Double-click `start-endoqi.bat` (Windows) or run `./start-endoqi.sh` (Mac/Linux).
   The app opens at `http://localhost:8765`. Keep the terminal window open.
   Camera access needs `localhost` or https, so opening `index.html` directly will not capture video.
3. Use Chrome or Edge, which support 4K recording and saving to a folder.

## Hardware
| Item | Notes |
|---|---|
| Capture card | Any **UVC** HDMI/SDI-to-USB grabber (shows up as a webcam). 1080p60: USB 3.0 card. **4K**: a 4K-input UVC card on USB 3.x, and an endoscopy processor with 4K output. |
| PC | 4K recording: recent i5/Ryzen 5 or better, 16 GB RAM, SSD. |
| Foot pedal | USB pedal that types a key. Default **F8 = capture image**, **F9 = start/stop video** (change in Settings). |

## Workflow
1. **Worklist → New procedure**: choose type (Colon/EGD/ERCP/EUS), site, UHID, age, sex.
2. **Capture**: live video at 720p, 1080p or 4K. Tag images (caecum, ICV, appendiceal orifice, papilla, …). Use the timers (caecum reached → withdrawal; cannulation; EUS inspection).
3. **Report**: structured fields with standard-specific required items (BBPS, polyps, cannulation, NSAID, stents, FNA/FNB passes …). Finalise → print/PDF with images.
4. **Follow-up**: 24-hour and 30-day lists (AIG method). Record adverse events with AGREE grade and AIG cost suffix (α–ε against a ₹3000 baseline).
5. **Quality**: QIs per procedure type with target, 95% CI, minimum-n warnings, rolling period, by-site breakdown, ADR funnel and VLAD/CUSUM chart.
6. **Exports**: CSVs per type, an adverse-event register, and a CSV compatible with `../colonoscopy-qa`. Back up regularly (Settings → Backup).

## Standards used
- Colonoscopy: ASGE/ACG 2024 quality indicators (ADR ≥35 %, caecal intubation ≥95 %, withdrawal ≥8 min, adequate prep ≥90 %, SSLDR ≥6 %); ESGE 2017; BSG/JAG 2016.
- ERCP: ASGE/ACG 2026 quality indicators (Anderson et al., *Am J Gastroenterol* 2026;121:80-95).
- EUS: ACG/ASGE 2025. EGD: ESGE 2016 and ASGE/ACG 2025. **The EGD/EUS targets are marked "verify"; check them against the source papers before you rely on them.**
- Adverse events: AGREE classification, plus the AIG-AGREE economic suffix (Katrevula et al., *Endosc Int Open* 2024; NCT05228353).
  AIG's internal report formats are not public, so the app follows their published audit method.

All targets can be edited in Settings.

## Data
Everything is kept in the browser's IndexedDB on this computer. Nothing is uploaded. Videos are saved to a folder you choose, or downloaded.
Clearing browser data deletes the database, so **back up**.
