# Handoff for Claude Code: EndoQI apps and AI polyp detection

Repo: `drshashi309/Google-stitch-skill` · work branch: `ccr-1b9e48a7-9h767n` (last commit `046b3f1`, Windows CI green).
Owner: a doctor and endoscopist in India. Read this first, then `endoqi-capture/README.md` and `operai-endoscopy/README.md`.

## 1. What the user asked for (in order)
1. Replicate Medtronic's **GI Genius** (AI polyp detection for colonoscopy) and add it to their endoscopy software.
2. The software is **EndoQI Capture**. It lives in this repo, not in a separate one.
3. After that: add the same AI to the Flutter desktop app and design AI screens in Stitch ("Both").
4. Rename the desktop app from "OPERAI Endoscopy" to **"EndoQI"**. Done.
5. "Build this on my PC" (not "PVT"). **Not done yet**: see section 6.

## 2. The two apps (separate, same repo)
| | EndoQI Capture (`endoqi-capture/`) | EndoQI desktop (`operai-endoscopy/`) |
|---|---|---|
| Type | Browser app (vanilla JS, IndexedDB) | Flutter Windows app (SQLite + files) |
| Start | `start-endoqi.bat` / `.sh`, which runs `serve.py` | `endoqi.exe` from the CI artifact |
| Link to OPERAI Clinic | No | Yes (`INTEGRATION.md`, launch args, FHIR/outbox) |
| Extra | Can play a recorded video file through the AI | Falls back to still grabs if the preview can't be copied |

The folder `operai-endoscopy/` and the Dart package `operai_endoscopy` keep their old names on purpose, because tests import the package. Only the display name, exe name (`endoqi.exe`), window title, report footer, docs and CI were renamed. Data folder: `Documents\EndoQI`, or the old `Documents\OPERAI Endoscopy` if it already exists.

They share patient-data-free things only: the detection method, the model file (`polyp.onnx`), the quality indicators and the ADR with/without AI comparison. They do **not** share patient data.

## 3. The AI feature (an original CADe, not a GI Genius copy)
- YOLO11n detector exported to ONNX (opset 17, fixed input, `nms=False`). Supported outputs: `[1,4+nc,N]`, `[1,N,4+nc]`, `[1,N,6]`.
- Pre-processing: letterbox, grey 114, RGB 0..1, CHW. Then decode, NMS, then a tracker.
- Tracker: a box must be seen in `minHits` frames (default 2). It is held for `holdMs` (350). Each confirmed track is one **AI alert**. A track ends after `max(700, 2*holdMs)` ms without a match.
- Alerts between "Caecum reached" and "Scope out" count as withdrawal alerts. After 30 s of AI use in a colonoscopy, the `cade` field is auto-set to "yes".
- The AI log per procedure is `{used, model, backend, alerts, alertsWithdrawal, activeSecs, events[]}` (JS) or `Procedure.ai` (Dart). Exports add the CSV columns `ai_minutes/ai_alerts/ai_alerts_withdrawal/ai_model`.
- Quality tab: ADR with vs without AI (observational, Wilson 95% CIs).
- **No trained model ships.** The user must train or supply `polyp.onnx`.

### Key files
- JS: `endoqi-capture/js/ai.js` (new), `js/app.js` (capture, file review, report, quality), `js/db.js` (IndexedDB v2 with a `models` store), `js/schema.js` (`cade` QI), `vendor/ort/` (ONNX Runtime Web 1.31.1, MIT), `serve.py` (COOP/COEP headers; needed for threaded WASM).
- Dart: `lib/ai/cade_core.dart` (pure maths), `cade_engine.dart` (`onnxruntime` 1.4.1, runs in a background isolate), `cade_controller.dart`; `lib/screens/capture.dart` (frame grab, boxes, AI button), `settings.dart`, `quality.dart`; `lib/qi.dart` (`adrByAi`).
- Training: `endoqi-capture/ai-training/` has `prepare_dataset.py` (masks to YOLO boxes, group-aware splits), `train.py`, `train_polyp_colab.ipynb` and a README. Verified end to end on **synthetic data only**.

## 4. Verify
- Browser: Playwright/Chromium checks were run (no JS errors; fake camera and played file gave exactly one alert per pass; `cade` auto-set after 35 s; printed report shows the AI line).
- Flutter (3.50.1): `cd operai-endoscopy && flutter analyze && flutter test`. Result: 2 existing `getDirectoryPath` deprecation infos, all tests pass. Real-model tests are skipped unless `OPERAI_TEST_MODEL=/path/polyp.onnx` is set. On Linux the ORT 1.15.1 `.so` must be on the library path (copied to `/usr/local/lib` in the old session).
- CI: `.github/workflows/build-windows.yml` ("Build EndoQI (Windows)") builds and tests on every push touching `operai-endoscopy/**`. The latest run on `046b3f1` succeeded. The artifact is **`endoqi-windows`**; unzip it and run `endoqi.exe`.

## 5. Decisions and caveats worth keeping
- Not a CDSCO/CE/FDA-cleared device. Framed as research, audit and teaching. Dataset licences vary (Kvasir-SEG, CVC-ClinicDB, ETIS, PolypGen). Ultralytics YOLO is AGPL-3.0, so check before distributing a trained model.
- Evidence wording in the UI is deliberately soft: randomised trials of CADe mostly report absolute ADR gains of about 5–10 points; some real-world studies found little or none.
- The repo is **public**. Never commit patient data or trained weights with patient-derived content. `.gitignore` already excludes `*.pt`, `*.onnx`, `models/*.onnx` and training data.
- Windows `camera` plugin has no frame streaming, so frames come from `RepaintBoundary.toImage` (with `takePicture` fallback after 15 black frames). **Untested with a real capture card.**
- ORT in the Dart package is 1.15.1, much older than the web build. Models exported at opset 17 work; newer ops may not.

## 6. Open items (suggested order)
1. **Build on the user's PC.** They said they will do this when they reach it. Steps: they create `Desktop\EndoQI`, open the Claude desktop app, go to Settings → Claude Code → Remote Control, and add that folder. Then call `list_computer_folders` and `request_computer_folder` (they approve the prompt). On the PC, check for Flutter and Visual Studio 2022 ("Desktop development with C++"), then `flutter build windows --release` in `operai-endoscopy/`. If that is a hassle, the CI `endoqi-windows` artifact is equivalent. At the time of writing, `list_computer_folders` returned empty.
2. **Test on real hardware:** capture card on Windows, frame grab, fps with a real model.
3. **Train a real model** (Colab notebook) and validate it on the user's own recorded withdrawals before any clinical use.
4. **Stitch AI screens** (capture screen with green box and alert chip; quality dashboard ADR with vs without AI). Blocked: the Stitch MCP needs an OAuth token (`STITCH_ACCESS_TOKEN`, `STITCH_PROJECT_ID`); the connector fails with "Incompatible auth server". Fallback: write the Stitch prompts for the user to paste.
5. **"Private repo":** the user wanted this in a private place; only the public repo is connected. They either need to make this repo private (GitHub settings) or create a private repo and connect it. Not decided.
6. Optional: decide whether to keep both apps or make the desktop app primary and add video-file review to it (asked, unanswered).
