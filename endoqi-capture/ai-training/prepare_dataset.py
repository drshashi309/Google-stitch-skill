"""Build a YOLO polyp-detection dataset from public polyp datasets that come as image + mask pairs.

Works with Kvasir-SEG, CVC-ClinicDB, CVC-ColonDB, ETIS-LaribPolypDB, PolypGen, SUN-SEG and similar:
each polyp in a mask (white on black) becomes one bounding box. Images without polyps
(e.g. normal colon frames) can be added as "negatives" so the model learns what is NOT a polyp.

Example (one source per --source, format  NAME=IMAGES_DIR:MASKS_DIR):

  python prepare_dataset.py --out data/polyps \
      --source kvasir=Kvasir-SEG/images:Kvasir-SEG/masks \
      --source clinicdb=CVC-ClinicDB/Original:CVC-ClinicDB/Ground_Truth \
      --test-source etis=ETIS/images:ETIS/masks \
      --negatives hyperkvasir_normal/

Splitting: frames from the same video look almost identical, so putting neighbours in both the
training and the test set gives falsely high scores. Use --group-regex to keep frames of one
sequence/patient together (for example  --group-regex "^(\\d+)_"  for files named 12_0034.png).
Whole datasets given with --test-source are kept apart as an external test set (the most honest check).
"""
import argparse, hashlib, random, re, shutil, sys
from pathlib import Path

import cv2
import numpy as np

IMG_EXT = {".jpg", ".jpeg", ".png", ".bmp", ".tif", ".tiff"}


def find_mask(img: Path, mask_dir: Path):
    for cand in [mask_dir / img.name, *[mask_dir / (img.stem + e) for e in IMG_EXT],
                 *[mask_dir / (img.stem + s + e) for s in ("_mask", "_m", "-mask") for e in IMG_EXT]]:
        if cand.exists():
            return cand
    return None


def mask_to_boxes(mask: np.ndarray, min_frac: float):
    """Connected components of a binary mask -> list of (cx, cy, w, h) normalised 0..1."""
    if mask.ndim == 3:
        mask = mask.max(axis=2)
    h, w = mask.shape
    _, binm = cv2.threshold(mask, 127, 255, cv2.THRESH_BINARY)
    n, _, stats, _ = cv2.connectedComponentsWithStats(binm.astype(np.uint8), connectivity=8)
    boxes = []
    for i in range(1, n):
        x, y, bw, bh, area = stats[i]
        if area < min_frac * h * w:          # specks / annotation noise
            continue
        boxes.append(((x + bw / 2) / w, (y + bh / 2) / h, bw / w, bh / h))
    return boxes


def parse_source(s: str):
    if "=" not in s or ":" not in s.split("=", 1)[1]:
        sys.exit(f"--source must look like NAME=IMAGES_DIR:MASKS_DIR, got {s!r}")
    name, rest = s.split("=", 1)
    imgs, masks = rest.rsplit(":", 1)
    return name, Path(imgs), Path(masks)


def group_of(name: str, stem: str, regex):
    if regex:
        m = re.search(regex, stem)
        if m:
            return f"{name}:{m.group(1)}"
    return f"{name}:{stem}"


def collect(name, img_dir, mask_dir, regex, min_frac):
    items, skipped = [], 0
    for img in sorted(p for p in img_dir.rglob("*") if p.suffix.lower() in IMG_EXT):
        mp = find_mask(img, mask_dir)
        if mp is None:
            skipped += 1
            continue
        mask = cv2.imread(str(mp), cv2.IMREAD_GRAYSCALE)
        if mask is None:
            skipped += 1
            continue
        items.append({"img": img, "boxes": mask_to_boxes(mask, min_frac), "group": group_of(name, img.stem, regex), "src": name})
    print(f"  {name}: {len(items)} images, {sum(len(i['boxes']) for i in items)} polyps" + (f", {skipped} without a mask skipped" if skipped else ""))
    return items


def split_groups(items, val_frac, test_frac, seed):
    groups = sorted({i["group"] for i in items})
    random.Random(seed).shuffle(groups)
    n = len(groups)
    n_test, n_val = int(round(n * test_frac)), int(round(n * val_frac))
    test, val = set(groups[:n_test]), set(groups[n_test:n_test + n_val])
    return {g: ("test" if g in test else "val" if g in val else "train") for g in groups}


def write(items, split_of, out: Path):
    counts = {}
    for it in items:
        sp = split_of(it)
        uniq = hashlib.md5(str(it["img"]).encode()).hexdigest()[:6]
        stem = f"{it['src']}_{it['img'].stem}_{uniq}"
        (out / "images" / sp).mkdir(parents=True, exist_ok=True)
        (out / "labels" / sp).mkdir(parents=True, exist_ok=True)
        shutil.copy2(it["img"], out / "images" / sp / (stem + it["img"].suffix.lower()))
        (out / "labels" / sp / (stem + ".txt")).write_text("".join(f"0 {cx:.6f} {cy:.6f} {w:.6f} {h:.6f}\n" for cx, cy, w, h in it["boxes"]))
        c = counts.setdefault(sp, [0, 0, 0])
        c[0] += 1; c[1] += len(it["boxes"]); c[2] += 0 if it["boxes"] else 1
    return counts


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", required=True, type=Path, help="output folder (YOLO format + data.yaml)")
    ap.add_argument("--source", action="append", default=[], help="NAME=IMAGES_DIR:MASKS_DIR, split into train/val/test")
    ap.add_argument("--test-source", action="append", default=[], help="NAME=IMAGES_DIR:MASKS_DIR, used ONLY as external test set")
    ap.add_argument("--negatives", action="append", default=[], type=Path, help="folder of images with no polyp (split like --source)")
    ap.add_argument("--group-regex", default=None, help="regex with one group = sequence/patient id taken from the file name")
    ap.add_argument("--val", type=float, default=0.15)
    ap.add_argument("--test", type=float, default=0.15, help="internal test fraction (0 if you only use --test-source)")
    ap.add_argument("--min-box", type=float, default=0.0005, help="ignore mask blobs smaller than this fraction of the image")
    ap.add_argument("--seed", type=int, default=0)
    a = ap.parse_args()
    if not a.source:
        sys.exit("Give at least one --source")
    if a.out.exists() and any(a.out.iterdir()):
        sys.exit(f"{a.out} is not empty; choose a new folder")

    print("Reading datasets…")
    items = []
    for s in a.source:
        items += collect(*parse_source(s), a.group_regex, a.min_box)
    for neg in a.negatives:
        n0 = len(items)
        for img in sorted(p for p in neg.rglob("*") if p.suffix.lower() in IMG_EXT):
            items.append({"img": img, "boxes": [], "group": group_of("neg", img.stem, a.group_regex), "src": "neg"})
        print(f"  negatives {neg}: {len(items) - n0} images")
    ext = []
    for s in a.test_source:
        ext += collect(*parse_source(s), a.group_regex, a.min_box)

    gsplit = split_groups(items, a.val, a.test, a.seed)
    counts = write(items, lambda it: gsplit[it["group"]], a.out)
    if ext:
        for sp, c in write(ext, lambda it: "test", a.out).items():
            o = counts.setdefault(sp, [0, 0, 0]); o[0] += c[0]; o[1] += c[1]; o[2] += c[2]
    if "test" not in counts:
        print("Warning: no test images. Use --test > 0 or --test-source.")
    yaml = f"path: {a.out.resolve()}\ntrain: images/train\nval: images/val\n" + ("test: images/test\n" if "test" in counts else "") + "names:\n  0: polyp\n"
    (a.out / "data.yaml").write_text(yaml)
    print("\nDone:")
    for sp in ("train", "val", "test"):
        if sp in counts:
            n, b, neg = counts[sp]
            print(f"  {sp:5s}: {n} images, {b} polyp boxes, {neg} images without polyp")
    print(f"  data file: {a.out / 'data.yaml'}")


if __name__ == "__main__":
    main()
