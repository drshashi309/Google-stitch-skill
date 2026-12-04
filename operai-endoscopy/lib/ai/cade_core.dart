// AI polyp detection (CADe) - pure Dart core: pre-processing, YOLO output decoding, NMS and tracking.
// No plugins here, so it is unit-tested (test/cade_test.dart). The ONNX session lives in cade_engine.dart.
// Same algorithm as EndoQI Capture's js/ai.js, so a model behaves the same in both apps.
import 'dart:math';
import 'dart:typed_data';

class Box {
  double x1, y1, x2, y2, score;
  Box(this.x1, this.y1, this.x2, this.y2, this.score);
  double get w => x2 - x1;
  double get h => y2 - y1;
  @override
  String toString() => 'Box(${x1.toStringAsFixed(1)},${y1.toStringAsFixed(1)},${x2.toStringAsFixed(1)},${y2.toStringAsFixed(1)} ${score.toStringAsFixed(2)})';
}

double iou(Box a, Box b) {
  final w = min(a.x2, b.x2) - max(a.x1, b.x1), h = min(a.y2, b.y2) - max(a.y1, b.y1);
  if (w <= 0 || h <= 0) return 0;
  final i = w * h;
  return i / (a.w * a.h + b.w * b.h - i);
}

List<Box> nms(List<Box> dets, double thr, {int maxDet = 20}) {
  dets.sort((a, b) => b.score.compareTo(a.score));
  final keep = <Box>[];
  for (final d in dets) {
    if (keep.every((k) => iou(k, d) < thr)) keep.add(d);
    if (keep.length >= maxDet) break;
  }
  return keep;
}

/// Letterbox geometry: frame (w×h) scaled by [r] and placed at ([px],[py]) inside a size×size input.
class Letterbox {
  final int size, w, h;
  final double r;
  final int px, py;
  Letterbox(this.size, this.w, this.h)
      : r = min(size / w, size / h),
        px = ((size - (w * min(size / w, size / h)).round()) / 2).floor(),
        py = ((size - (h * min(size / w, size / h)).round()) / 2).floor();
}

/// RGBA bytes (w×h) -> Float32 CHW tensor data (1×3×size×size), RGB 0..1, grey (114) padding, nearest sampling.
Float32List preprocessRgba(Uint8List rgba, int w, int h, Letterbox lb) {
  final s = lb.size, n = s * s, out = Float32List(3 * n);
  const pad = 114 / 255;
  final nw = (w * lb.r).round(), nh = (h * lb.r).round();
  for (var y = 0; y < s; y++) {
    final sy = y - lb.py;
    final inY = sy >= 0 && sy < nh;
    final int srcY = inY ? min<int>(h - 1, (sy / lb.r).floor()) : 0;
    for (var x = 0; x < s; x++) {
      final i = y * s + x, sx = x - lb.px;
      if (!inY || sx < 0 || sx >= nw) {
        out[i] = pad;
        out[n + i] = pad;
        out[2 * n + i] = pad;
        continue;
      }
      final int j = (srcY * w + min<int>(w - 1, (sx / lb.r).floor())) * 4;
      out[i] = rgba[j] / 255;
      out[n + i] = rgba[j + 1] / 255;
      out[2 * n + i] = rgba[j + 2] / 255;
    }
  }
  return out;
}

/// Mean brightness of a sparse sample, used to notice a frame grab that returns only black.
double meanLuma(Uint8List rgba) {
  if (rgba.length < 4) return 0;
  var s = 0.0, c = 0;
  for (var j = 0; j + 2 < rgba.length; j += 4 * 97) {
    s += (rgba[j] + rgba[j + 1] + rgba[j + 2]) / 3;
    c++;
  }
  return c == 0 ? 0 : s / c;
}

enum OutFormat { yoloChannelsFirst, yoloChannelsLast, endToEnd, unsupported }

/// [1, 4+nc, N] (YOLOv5u/8/11/12, as ai-training/train.py exports), [1, N, 4+nc], or end-to-end [1, N, 6].
OutFormat describe(List<int> d) {
  if (d.length != 3) return OutFormat.unsupported;
  if (d[1] >= 5 && d[1] < d[2]) return OutFormat.yoloChannelsFirst;
  if (d[2] == 6 && d[1] <= 1000) return OutFormat.endToEnd;
  if (d[2] >= 5 && d[2] < d[1]) return OutFormat.yoloChannelsLast;
  return OutFormat.unsupported;
}

/// Decode a flat output tensor to boxes in frame pixels (after NMS).
List<Box> decode(List<double> a, List<int> dims, Letterbox lb, {double conf = 0.35, double iouThr = 0.45}) {
  final fmt = describe(dims), dets = <Box>[];
  void add(double x1, double y1, double x2, double y2, double sc) {
    x1 = max(0, (x1 - lb.px) / lb.r);
    x2 = min(lb.w.toDouble(), (x2 - lb.px) / lb.r);
    y1 = max(0, (y1 - lb.py) / lb.r);
    y2 = min(lb.h.toDouble(), (y2 - lb.py) / lb.r);
    if (x2 - x1 > 4 && y2 - y1 > 4) dets.add(Box(x1, y1, x2, y2, sc));
  }

  switch (fmt) {
    case OutFormat.yoloChannelsFirst:
      final c = dims[1], n = dims[2];
      for (var i = 0; i < n; i++) {
        var b = 0.0;
        for (var k = 4; k < c; k++) {
          final v = a[k * n + i];
          if (v > b) b = v;
        }
        if (b >= conf) {
          final cx = a[i], cy = a[n + i], w = a[2 * n + i], h = a[3 * n + i];
          add(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2, b);
        }
      }
    case OutFormat.yoloChannelsLast:
      final n = dims[1], c = dims[2];
      for (var i = 0; i < n; i++) {
        final o = i * c;
        var b = 0.0;
        for (var k = 4; k < c; k++) {
          if (a[o + k] > b) b = a[o + k];
        }
        if (b >= conf) add(a[o] - a[o + 2] / 2, a[o + 1] - a[o + 3] / 2, a[o] + a[o + 2] / 2, a[o + 1] + a[o + 3] / 2, b);
      }
    case OutFormat.endToEnd:
      for (var i = 0; i < dims[1]; i++) {
        final o = i * 6;
        if (a[o + 4] >= conf) add(a[o], a[o + 1], a[o + 2], a[o + 3], a[o + 4]);
      }
      return dets;
    case OutFormat.unsupported:
      return dets;
  }
  return nms(dets, iouThr);
}

class Track {
  final int id;
  Box box;
  int hits = 1, first, last, confirmedAt = 0;
  double conf, maxConf;
  bool confirmed = false, withdrawal = false;
  Track(this.id, this.box, int now)
      : first = now,
        last = now,
        conf = box.score,
        maxConf = box.score;
}

/// A box must be seen in [minHits] frames before it is shown (fewer flickering false alarms) and stays on screen for
/// [holdMs] after its last hit. Each confirmed track is one "AI alert".
class Tracker {
  int minHits, holdMs;
  final List<Track> tracks = [];
  int _next = 1;
  void Function(Track t)? onAlert, onEnd;
  Tracker({this.minHits = 2, this.holdMs = 350, this.onAlert, this.onEnd});

  void update(List<Box> dets, int now) {
    final used = <int>{};
    for (final t in tracks) {
      var best = -1;
      var bi = 0.15;
      for (var i = 0; i < dets.length; i++) {
        if (used.contains(i)) continue;
        final v = iou(t.box, dets[i]);
        if (v > bi) {
          bi = v;
          best = i;
        }
      }
      if (best < 0) continue;
      final d = dets[best];
      used.add(best);
      const k = 0.55;
      t.box = Box(t.box.x1 + (d.x1 - t.box.x1) * k, t.box.y1 + (d.y1 - t.box.y1) * k, t.box.x2 + (d.x2 - t.box.x2) * k, t.box.y2 + (d.y2 - t.box.y2) * k, d.score);
      t.hits++;
      t.last = now;
      t.conf = d.score;
      t.maxConf = max(t.maxConf, d.score);
      _confirm(t, now);
    }
    for (var i = 0; i < dets.length; i++) {
      if (used.contains(i)) continue;
      final t = Track(_next++, dets[i], now);
      tracks.add(t);
      _confirm(t, now);
    }
    final gone = tracks.where((t) => now - t.last > max(700, 2 * holdMs)).toList();
    for (final t in gone) {
      if (t.confirmed) onEnd?.call(t);
    }
    tracks.removeWhere(gone.contains);
  }

  void _confirm(Track t, int now) {
    if (!t.confirmed && t.hits >= minHits) {
      t.confirmed = true;
      t.confirmedAt = now;
      onAlert?.call(t);
    }
  }

  /// Boxes to draw now.
  Iterable<Track> visible(int now) => tracks.where((t) => t.confirmed && now - t.last <= holdMs);

  void clear() {
    for (final t in tracks) {
      if (t.confirmed) onEnd?.call(t);
    }
    tracks.clear();
  }
}
