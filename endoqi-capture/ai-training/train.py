"""Train a polyp detector and export it for EndoQI Capture.

  pip install ultralytics onnx onnxslim
  python train.py --data data/polyps/data.yaml                 # GPU strongly recommended (Google Colab is fine)

Output: runs/polyp/<name>/weights/best.pt  and  polyp.onnx  (load polyp.onnx in EndoQI Capture → Settings → AI
polyp detection, or copy it to endoqi-capture/models/polyp.onnx). A report with test-set sensitivity and
precision is written to polyp_model_report.txt; keep it with the model.

Ultralytics is AGPL-3.0 licensed (a commercial licence is available from Ultralytics). Check the licence of every
dataset you train on: several polyp datasets allow research/education use only.
"""
import argparse, datetime, json, shutil, sys
from pathlib import Path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, help="data.yaml made by prepare_dataset.py")
    ap.add_argument("--model", default="yolo11n.pt", help="starting weights: yolo11n.pt (fast, default), yolo11s.pt (more accurate, slower); "
                    "a .yaml (e.g. yolo11n.yaml) trains from scratch")
    ap.add_argument("--epochs", type=int, default=100)
    ap.add_argument("--imgsz", type=int, default=640, help="640 is a good balance; 512 or 416 runs faster in the browser")
    ap.add_argument("--batch", type=int, default=16)
    ap.add_argument("--device", default=None, help="0 for first GPU, cpu for processor")
    ap.add_argument("--name", default="polyp")
    ap.add_argument("--out", default="polyp.onnx")
    ap.add_argument("--workers", type=int, default=4)
    a = ap.parse_args()

    from ultralytics import YOLO

    model = YOLO(a.model)
    # Endoscopy-appropriate augmentation: the scope rotates freely, so flips/rotations are valid;
    # strong colour shifts are kept mild because colour is a real clue (and processors differ a little).
    model.train(data=a.data, epochs=a.epochs, imgsz=a.imgsz, batch=a.batch, device=a.device, project=str(Path("runs/polyp").resolve()), name=a.name,
                exist_ok=True, workers=a.workers, patience=30, cos_lr=True, close_mosaic=10,
                fliplr=0.5, flipud=0.5, degrees=90.0, translate=0.1, scale=0.5, mosaic=1.0, mixup=0.0,
                hsv_h=0.01, hsv_s=0.4, hsv_v=0.3, single_cls=True, plots=True)

    best = Path(model.trainer.best)
    print(f"\nBest weights: {best}")
    model = YOLO(str(best))

    lines = [f"EndoQI polyp model report – {datetime.datetime.now():%Y-%m-%d %H:%M}", f"weights: {best}", f"data: {a.data}", f"imgsz: {a.imgsz}", ""]
    for split in ("val", "test"):
        try:
            m = model.val(data=a.data, split=split, imgsz=a.imgsz, device=a.device, plots=False, verbose=False)
        except Exception as e:  # no test split
            lines.append(f"{split}: not evaluated ({e})")
            continue
        p, r, m50, m5095 = (float(x) for x in m.box.mean_results())
        lines.append(f"{split}: precision {p:.3f} · recall (box sensitivity) {r:.3f} · mAP50 {m50:.3f} · mAP50-95 {m5095:.3f}")
    lines += ["", "Interpretation: recall = share of annotated polyps the model boxes; precision = share of boxes that are polyps.",
              "These are per-box scores on still images. Check the model on full withdrawal videos from YOUR unit before relying on it,",
              "and record false alarms per minute. Not a medical device."]

    # ONNX for the browser: fixed input size, no built-in NMS (EndoQI does NMS + tracking itself), opset 17.
    onnx_path = model.export(format="onnx", imgsz=a.imgsz, opset=17, simplify=True, dynamic=False, half=False, nms=False)
    shutil.copy2(onnx_path, a.out)
    lines.append(f"\nONNX model: {Path(a.out).resolve()} ({Path(a.out).stat().st_size / 1e6:.1f} MB)")
    report = "\n".join(lines)
    Path("polyp_model_report.txt").write_text(report + "\n")
    print("\n" + report)


if __name__ == "__main__":
    sys.exit(main())
