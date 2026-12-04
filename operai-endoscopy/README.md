# OPERAI Endoscopy

A native desktop app for endoscopy image capture, structured reports and quality monitoring. It is built in Flutter, in the same stack and design system as OPERAI Clinic. It needs no browser and no Electron.

It covers colonoscopy, EGD, ERCP and EUS. Everything runs locally: there is no server and no internet connection.

> **Not a certified medical device.** The app is a documentation and audit aid. It is not registered with CDSCO or any other regulator. The clinical decisions and the signed report remain the endoscopist's.
>
> The quality targets for colonoscopy and ERCP follow the published ASGE/ACG, ESGE and BSG standards. The EGD and EUS targets are marked **verify**: check them against your unit's own standards in **Settings → Quality targets**.

## What it does

| Screen | Purpose |
|---|---|
| **Worklist** | Orders sent by OPERAI Clinic, plus all procedures with filters. Start, capture, report, PDF. |
| **Capture** | Live video from a capture card. **F8** or a foot pedal takes a still and **F9** starts or stops recording (H.264 MP4). Each image is tagged with a landmark (caecum, appendiceal orifice, retroflexion, …), and the tags fill the quality fields automatically. There are timers for insertion and withdrawal. |
| **Report** | Structured fields by procedure type, an image selection for the report, AGREE-graded adverse events and 24-hour / 30-day follow-up. Printing and the PDF go to A4. **Finalise** locks the record and sends it to OPERAI Clinic. |
| **Follow-up** | Calls that are due at 24 hours and at 30 days. |
| **Quality** | Quality indicators (ADR, CIR, withdrawal time, BBPS, cannulation rate, …) for each endoscopist and centre, with Wilson 95% CIs and minimum-n flags. Also funnel plots, a VLAD chart, an adverse-event matrix with AIG-AGREE economic grading, and CSV exports. |
| **Settings** | Hospital details and logo, centres, endoscopists, capture resolution / fps / bitrate, keys, quality targets, OPERAI Clinic folders, data folder and backup, demo data. |

## AI polyp detection (CADe)

A real-time "second observer" during colonoscopy: a green box appears around anything the AI model thinks is a polyp.
It is the same feature, and uses the same model files, as EndoQI Capture's AI (`../endoqi-capture/js/ai.js`).

- **Model**: none is included. Train one with EndoQI Capture's kit (`../endoqi-capture/ai-training/`, Google Colab notebook
  included) and load the `.onnx` file in **Settings → AI polyp detection**. It is copied into the data folder (`models/`).
- **Runs on this PC** with ONNX Runtime 1.15 (the `onnxruntime` package; `onnxruntime.dll` ships next to the exe), in a
  background isolate so the video stays smooth. Nothing is uploaded.
- **Capture screen**: **AI polyp detection** button or **F7**. The camera plugin cannot stream frames on Windows, so the AI
  reads a downscaled copy of the live preview (about 10 frames per second by default). If a capture card's preview
  cannot be copied (black frames), it switches to taking stills automatically (slower).
  A box shows only after it is seen in 2 frames (adjustable). Optional beep and automatic still (tag "Polyp") per detection.
- **Logging and quality**: each new box is an *AI alert* for the open procedure (alerts after "Caecum reached" are counted
  as withdrawal alerts). After 30 s of AI use the colonoscopy's *AI / CADe used* field is set to Yes. The Quality screen
  shows the share of colonoscopies with AI and **ADR with vs without AI** per endoscopist with 95% CIs. The PDF report
  notes AI use, and the CSV export has `ai_minutes`, `ai_alerts`, `ai_alerts_withdrawal` and `ai_model`.

**Limits**: the model misses polyps and gives false alarms; its quality depends entirely on its training data. Validate it
on your own recorded withdrawals first (method in `../endoqi-capture/ai-training/README.md`). Not a cleared medical device.

Tests: `flutter test` runs the AI maths (decoding, NMS, tracking). To include the real-model tests:
`OPERAI_TEST_MODEL=path/to/polyp.onnx flutter test` (on Linux, `libonnxruntime.so.1.15.1` from the onnxruntime package
must be on the library path).

## Hardware

- **Video source:** any UVC capture card that Windows shows as a camera, taking HDMI, SDI or DVI from the endoscopy processor. Use USB 3 for 1080p60 or 4K; on USB 2, expect 1080p at 30 fps at most.
- **Foot pedal:** any USB pedal that can send a keystroke. Set it to F8 for a still, or to F9 for recording. The keys can be changed in Settings.
- **PC:** Windows 10 or 11 (64-bit), 8 GB RAM. Use an SSD for 4K recording.

## Data

Everything is kept in one folder, by default **Documents\OPERAI Endoscopy** (this can be changed in Settings):

```
endoscopy.db       SQLite: procedures, images, settings index
settings.json
images/<year>/<date>_<uhid>_<id>/NN.jpg
videos/<year>/...  MP4 recordings
reports/<year>/... PDF reports
exports/           CSV exports
backups/           database copies (Settings → Back up now)
operai/inbox       orders from OPERAI Clinic
operai/outbox      finished procedures for OPERAI Clinic
```

CSV exports identify patients by **UHID only**, never by name. Back up the whole folder, because images and videos are not stored inside the database.

## Build

### Windows (main target)

Every push runs the GitHub Actions workflow `.github/workflows/build-windows.yml`, which builds the app on Windows. Download the **operai-endoscopy-windows** artifact from the run, unzip it, and run `operai_endoscopy.exe`.

To build it yourself, you need Flutter 3.50+ and Visual Studio 2022 with "Desktop development with C++":

```
cd operai-endoscopy
flutter pub get
flutter build windows --release
```

The output is in `build\windows\x64\runner\Release\`. Copy the whole folder: the exe needs the DLLs and the `data\` folder next to it.

### Other platforms

The app also builds on Linux (`flutter build linux`) and macOS. Live capture on those platforms is not tested: on Linux, images can only be added from files.

### Tests

```
flutter test
```

The tests cover the quality maths (Wilson CIs, funnel, VLAD, minimum-n) and a full workflow: order → images → finalise → FHIR package.

## OPERAI Clinic

OPERAI Clinic can start this app with the patient already filled in, or drop orders into the inbox. When a procedure is finalised, this app writes a package to the outbox containing a PDF, images, `result.json` and a FHIR R4 bundle. The full contract is in [INTEGRATION.md](INTEGRATION.md).

## Licences

The app uses these fonts: Inter and JetBrains Mono (SIL OFL 1.1) and DejaVu Sans (Bitstream Vera licence). Their licence texts are in `assets/fonts/licenses/`.
