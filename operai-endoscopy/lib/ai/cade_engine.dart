// ONNX Runtime session for the polyp-detection model (onnxruntime package: onnxruntime.dll on Windows,
// bundled with the app). Inference runs in a background isolate (runAsync) so the video stays smooth.
import 'dart:io';
import 'dart:typed_data';
import 'package:onnxruntime/onnxruntime.dart';
import 'cade_core.dart';

class CadeEngine {
  OrtSession? _session;
  late String _input, _output;
  int size = 640;
  OutFormat format = OutFormat.unsupported;
  String modelPath = '';
  double lastMs = 0;

  bool get ready => _session != null;

  /// Loads and test-runs the model. Throws with a readable message if it is not a usable detection model.
  Future<void> load(String path, {int fallbackSize = 640, int threads = 0}) async {
    close();
    final f = File(path);
    if (!f.existsSync()) throw Exception('Model file not found: $path');
    OrtEnv.instance.init();
    final opt = OrtSessionOptions()
      ..setSessionGraphOptimizationLevel(GraphOptimizationLevel.ortEnableAll)
      ..setIntraOpNumThreads(threads > 0 ? threads : (Platform.numberOfProcessors - 1).clamp(1, 4));
    final s = OrtSession.fromBuffer(f.readAsBytesSync(), opt);
    opt.release();
    _input = s.inputNames.first;
    _output = s.outputNames.first;
    _session = s;
    modelPath = path;
    // Find the input size: try the user's size, then common sizes, until the model accepts one.
    List<int>? badShape;
    for (final sz in {fallbackSize, 640, 320, 416, 512, 800}) {
      try {
        size = sz;
        // Synchronous run here: a wrong size throws at once (in the background isolate it would never answer).
        final r = await _run(Float32List(3 * sz * sz)..fillRange(0, 3 * sz * sz, 0.45), background: false);
        format = describe(r.$2);
        if (format != OutFormat.unsupported) return;
        badShape = r.$2;
        break;
      } catch (_) {
        // wrong input size for this model: try the next one
      }
    }
    if (badShape != null) {
      close();
      throw Exception('Unsupported model output shape $badShape. Export a YOLO detection model to ONNX (see ai-training in EndoQI Capture).');
    }
    close();
    throw Exception('The model did not accept a 1×3×N×N image input.');
  }

  Future<(List<double>, List<int>)> _run(Float32List chw, {bool background = true}) async {
    final t0 = DateTime.now();
    final input = OrtValueTensor.createTensorWithDataList(chw, [1, 3, size, size]);
    final ro = OrtRunOptions();
    List<OrtValue?> outs;
    try {
      outs = background ? await _session!.runAsync(ro, {_input: input}, [_output]) ?? const <OrtValue?>[] : _session!.run(ro, {_input: input}, [_output]);
    } finally {
      input.release();
      ro.release();
    }
    final v = outs.isEmpty ? null : outs.first?.value;
    for (final o in outs) {
      o?.release();
    }
    if (v == null) throw Exception('The model returned no output.');
    final dims = <int>[];
    Object? x = v;
    while (x is List) {
      dims.add(x.length);
      x = x.isEmpty ? null : x.first;
    }
    final flat = <double>[];
    void walk(Object? o) {
      if (o is List<double>) {
        flat.addAll(o);
      } else if (o is List) {
        for (final e in o) {
          walk(e);
        }
      } else if (o is num) {
        flat.add(o.toDouble());
      }
    }

    walk(v);
    lastMs = DateTime.now().difference(t0).inMicroseconds / 1000;
    return (flat, dims);
  }

  /// One frame (RGBA, w×h) -> boxes in frame pixels.
  Future<List<Box>> detect(Uint8List rgba, int w, int h, {double conf = 0.35, double iouThr = 0.45}) async {
    if (_session == null) return const [];
    final lb = Letterbox(size, w, h);
    final r = await _run(preprocessRgba(rgba, w, h, lb));
    return decode(r.$1, r.$2, lb, conf: conf, iouThr: iouThr);
  }

  void close() {
    _session?.release();
    _session = null;
    format = OutFormat.unsupported;
  }
}
