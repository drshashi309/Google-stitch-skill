import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:operai_endoscopy/ai/cade_core.dart';
import 'package:operai_endoscopy/ai/cade_engine.dart';

/// Synthetic "colon" frame: reddish mucosa with a pale ellipse (cx, cy, rx, ry) = the polyp.
Uint8List frame(int w, int h, {List<int>? polyp}) {
  final b = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final j = (y * w + x) * 4;
      var r = 175, g = 75, bl = 55;
      if (polyp != null) {
        final dx = (x - polyp[0]) / polyp[2], dy = (y - polyp[1]) / polyp[3];
        if (dx * dx + dy * dy <= 1) {
          r = 235;
          g = 170;
          bl = 140;
        }
      }
      b[j] = r;
      b[j + 1] = g;
      b[j + 2] = bl;
      b[j + 3] = 255;
    }
  }
  return b;
}

void main() {
  group('pre-processing', () {
    test('letterbox keeps aspect ratio and centres the frame', () {
      final lb = Letterbox(640, 1920, 1080);
      expect(lb.r, closeTo(1 / 3, 1e-9));
      expect(lb.px, 0);
      expect(lb.py, 140);
    });
    test('pads with grey and copies pixels as RGB 0..1, CHW', () {
      final lb = Letterbox(8, 8, 4);
      final t = preprocessRgba(frame(8, 4), 8, 4, lb);
      expect(t.length, 3 * 64);
      expect(t[0], closeTo(114 / 255, 1e-6)); // top padding row
      expect(t[2 * 8], closeTo(175 / 255, 1e-6)); // first image row, red channel
      expect(t[64 + 2 * 8], closeTo(75 / 255, 1e-6)); // green channel
    });
    test('black frame is detected', () {
      expect(meanLuma(Uint8List(4000)), 0);
      expect(meanLuma(frame(20, 20)), greaterThan(50));
    });
  });

  group('decoding', () {
    test('YOLOv8/11 channels-first output, mapped back to frame pixels, with NMS', () {
      // 3 candidates in a 640 input from a 1280×720 frame (r = 0.5, py = 140). Two overlap.
      const n = 10; // real models have thousands; unused slots stay 0
      final a = List<double>.filled(5 * n, 0);
      void put(int i, double cx, double cy, double w, double h, double s) {
        a[i] = cx;
        a[n + i] = cy;
        a[2 * n + i] = w;
        a[3 * n + i] = h;
        a[4 * n + i] = s;
      }

      put(0, 320, 320, 100, 100, 0.9);
      put(1, 325, 322, 100, 100, 0.8);
      put(2, 100, 200, 40, 40, 0.2); // below threshold
      final lb = Letterbox(640, 1280, 720);
      final boxes = decode(a, [1, 5, n], lb, conf: 0.35);
      expect(boxes.length, 1);
      expect(boxes.first.score, 0.9);
      expect(boxes.first.x1, closeTo((270 - lb.px) / lb.r, 1e-6));
      expect(boxes.first.y1, closeTo((270 - lb.py) / lb.r, 1e-6));
    });
    test('end-to-end [1, N, 6] output', () {
      final lb = Letterbox(640, 640, 640);
      final boxes = decode([10, 10, 110, 60, 0.7, 0, 0, 0, 5, 5, 0.1, 0], [1, 2, 6], lb);
      expect(boxes.length, 1);
      expect(boxes.first.w, 100);
    });
    test('format detection', () {
      expect(describe([1, 5, 8400]), OutFormat.yoloChannelsFirst);
      expect(describe([1, 8400, 5]), OutFormat.yoloChannelsLast);
      expect(describe([1, 300, 6]), OutFormat.endToEnd);
      expect(describe([1, 1000]), OutFormat.unsupported);
    });
  });

  group('tracking', () {
    test('a box needs minHits frames, raises one alert, and ends after it disappears', () {
      final alerts = <Track>[], ended = <Track>[];
      final tr = Tracker(minHits: 2, holdMs: 350, onAlert: alerts.add, onEnd: ended.add);
      var t = 0;
      tr.update([Box(100, 100, 200, 200, 0.8)], t);
      expect(tr.visible(t), isEmpty);
      for (var i = 1; i <= 10; i++) {
        t += 66;
        tr.update([Box(100.0 + i * 3, 100, 200.0 + i * 3, 200, 0.8)], t);
      }
      expect(alerts.length, 1);
      expect(tr.visible(t).length, 1);
      t += 300;
      tr.update([], t);
      expect(tr.visible(t).length, 1, reason: 'held briefly after the last hit');
      t += 800;
      tr.update([], t);
      expect(tr.visible(t), isEmpty);
      expect(ended.length, 1);
    });
    test('a one-frame flash is never shown', () {
      final alerts = <Track>[];
      final tr = Tracker(minHits: 2, onAlert: alerts.add);
      tr.update([Box(0, 0, 50, 50, 0.9)], 0);
      tr.update([], 66);
      tr.update([Box(300, 300, 350, 350, 0.9)], 132);
      expect(alerts, isEmpty);
    });
  });

  // Runs the real ONNX model when one is given:  OPERAI_TEST_MODEL=/path/polyp.onnx flutter test
  // (on Linux also set LD_LIBRARY_PATH to the onnxruntime package's linux/ folder).
  final model = Platform.environment['OPERAI_TEST_MODEL'] ?? '';
  test('real model finds a synthetic polyp', () async {
    final e = CadeEngine();
    await e.load(model, fallbackSize: 320);
    expect(e.format, isNot(OutFormat.unsupported));
    final hit = await e.detect(frame(768, 576, polyp: [400, 300, 55, 42]), 768, 576, conf: 0.3);
    expect(hit, isNotEmpty);
    final b = hit.first;
    expect((b.x1 + b.x2) / 2, closeTo(400, 40));
    expect((b.y1 + b.y2) / 2, closeTo(300, 40));
    final none = await e.detect(frame(768, 576), 768, 576, conf: 0.3);
    expect(none, isEmpty);
    // ignore: avoid_print
    print('model ${e.size}px, ${e.lastMs.toStringAsFixed(0)} ms/frame, box $b, max ${hit.map((x) => x.score).reduce(max)}');
    e.close();
  }, skip: model.isEmpty ? 'set OPERAI_TEST_MODEL to run' : false);
}
