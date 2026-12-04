# Training the EndoQI polyp-detection model

EndoQI Capture's AI polyp detection (CADe) runs any **YOLO object-detection model exported to ONNX**.
This folder trains one from public polyp datasets. The app does not include a model: a model is only as good as
its training data and its validation in your unit. Use this kit to make one, check it, and then load it.

> **Not a medical device.** A model trained with this kit has no regulatory clearance (CDSCO, CE or FDA).
> Use it for research, audit, teaching and second-reader review alongside, never instead of, careful endoscopy.
> Using it to guide patient care at scale needs a formal clinical study and regulatory approval.

## Quickest route: Google Colab (free GPU)
1. Open [`train_polyp_colab.ipynb`](train_polyp_colab.ipynb) in Google Colab (File → Upload notebook).
2. Runtime → Change runtime type → **T4 GPU**.
3. Put the datasets (zip files) in your Google Drive, as the notebook describes, and run the cells in order.
4. It produces `polyp.onnx` and `polyp_model_report.txt`. Download both.
5. In EndoQI Capture: **Settings → AI polyp detection → Load model file…** and choose `polyp.onnx`.
   (Or copy it to `endoqi-capture/models/polyp.onnx`; the app loads it from there if no model is stored.)

## On your own computer (needs an NVIDIA GPU for reasonable speed)
```
pip install ultralytics onnx onnxslim
python prepare_dataset.py --out data/polyps \
    --source kvasir=Kvasir-SEG/images:Kvasir-SEG/masks \
    --source clinicdb=CVC-ClinicDB/Original:CVC-ClinicDB/Ground_Truth \
    --test-source etis=ETIS-LaribPolypDB/images:ETIS-LaribPolypDB/masks \
    --negatives hyper-kvasir/normal-cecum
python train.py --data data/polyps/data.yaml          # add --device cpu to run without a GPU (very slow)
```

## Datasets
Public polyp datasets with masks or boxes. **Read each licence before use**: several allow research and education only,
and some must be requested from the authors.

| Dataset | What it has | Notes |
|---|---|---|
| Kvasir-SEG (Simula, Norway) | 1,000 polyp images with masks | Good starting set. Research/education licence. |
| CVC-ClinicDB (Barcelona) | 612 frames from colonoscopy sequences, masks | Frames of one sequence look alike: keep them together (`--group-regex`). |
| CVC-ColonDB | 380 frames from 15 videos, masks | |
| ETIS-LaribPolypDB | 196 images, many small/flat polyps, masks | Hard; ideal as the **external test set** (`--test-source`). |
| PolypGen (EndoCV) | Images from 6 centres, masks | Different centres and processors: good for generalisation. |
| SUN-SEG / SUN Colonoscopy Video Database | Full video cases with boxes | Access by request; best for video-level testing. |
| LDPolypVideo | Videos with boxes | Large, mixed quality. |
| HyperKvasir | Labelled normal findings (e.g. normal caecum) | Use normal colon classes as **negatives** (no polyp). |

Tips:
- Add negatives (normal mucosa, bubbles, stool, retroflexion views): they reduce false alarms more than anything else.
- Train on several centres and keep one whole dataset or centre aside as the external test.
- Add your own unit's images if you can (with ethics approval, de-identified). Annotate them with a free tool such as CVAT or Label Studio in YOLO format.

## Choosing size and speed
| Model | Input | Browser speed (rough) | Use when |
|---|---|---|---|
| `yolo11n` (default) | 640 | real-time on a recent PC with a graphics card (WebGPU) | most units |
| `yolo11n` | 416–512 | faster; usable on processor only | no graphics card |
| `yolo11s` | 640 | slower, usually more accurate | strong GPU |

The app shows the measured milliseconds per frame and frames per second under the AI button.
Aim for at least 10 AI frames per second during withdrawal.

## Checking the model before you use it (please do this)
`polyp_model_report.txt` gives box-level precision and recall on still images. Real use is different, so also:
1. Record 10–20 full withdrawals in your unit (EndoQI **Record**), with the polyps noted by an experienced endoscopist.
2. Play each in EndoQI (**Capture → Open video file…**) with AI on, and note:
   - **Per-polyp sensitivity**: polyps boxed at least once ÷ polyps present.
   - **False alarms per minute** of withdrawal (boxes on folds, bubbles, stool, instruments).
   - **Delay**: how long after the polyp appears the box shows.
3. Adjust *Sensitivity* and *Frames needed before a box shows* in Settings, and repeat.
4. Keep the report and your validation notes with the model file, and record the model name with each procedure
   (EndoQI does this automatically).

## What the app expects
- ONNX, opset 17 or newer, one input `[1, 3, H, W]` (RGB, 0–1, letterboxed with grey 114), fixed size.
- Output `[1, 4+classes, N]` (YOLOv8/11/12 style, as `train.py` exports), `[1, N, 4+classes]`, or end-to-end
  `[1, N, 6]` = x1, y1, x2, y2, score, class (YOLOv10/YOLO26, or exports with `nms=True`). Every class counts as "polyp".

## Licences
- Ultralytics YOLO (used by `train.py`) is AGPL-3.0; for closed commercial products Ultralytics sells a licence.
- ONNX Runtime Web (in `../vendor/ort`) is MIT.
- Dataset licences vary (see above).
