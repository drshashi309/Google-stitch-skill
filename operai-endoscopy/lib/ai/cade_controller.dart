// Runs AI polyp detection on the live video and logs it to the open procedure.
// The capture screen supplies frames ([grabber]) and draws [tracker.visible] boxes; each confirmed box is one
// "AI alert". After 30 s of use in a colonoscopy the report's "AI / CADe used" field is set to Yes.
//
// NOT a certified medical device: an aid that the endoscopist must check, never a diagnosis.
import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as pth;
import '../app_state.dart';
import 'cade_core.dart';
import 'cade_engine.dart';

typedef Frame = ({Uint8List rgba, int w, int h});

class CadeController extends ChangeNotifier {
  final AppState app;
  final engine = CadeEngine();
  late final Tracker tracker = Tracker(onAlert: _onAlert, onEnd: _onEnd);
  bool enabled = false, loading = false;
  String error = '';
  String source = ''; // how frames are obtained: 'preview' or 'stills'
  int frameW = 0, frameH = 0;
  Future<Frame?> Function()? grabber; // set by the capture screen while it is open
  void Function(Track t)? onSnapshot; // capture screen: save a still for a new alert
  Timer? _loop;
  bool _busy = false;
  int _activeSince = 0, _lastSave = 0;
  String _procId = '';
  final _stamps = <int>[];

  CadeController(this.app);

  bool get ready => engine.ready;
  double get fps => _stamps.length < 2 ? 0 : (_stamps.length - 1) * 1000 / (_stamps.last - _stamps.first);
  int get alerts => (app.cur?.ai['alerts'] as int?) ?? 0;

  String modelFile() {
    final m = app.s.aiModel;
    return m.isEmpty ? '' : (pth.isAbsolute(m) ? m : app.store.abs(m));
  }

  /// Copies a chosen .onnx into <data>/models/ and loads it.
  Future<bool> installModel(String path) async {
    final dir = Directory(app.store.abs('models'))..createSync(recursive: true);
    final name = pth.basename(path);
    final dest = pth.join(dir.path, name);
    if (pth.canonicalize(path) != pth.canonicalize(dest)) File(path).copySync(dest);
    app.s.aiModel = pth.join('models', name);
    app.store.saveSettings();
    return load();
  }

  Future<bool> load() async {
    final f = modelFile();
    if (f.isEmpty) {
      error = 'No AI model loaded. Add a polyp model (.onnx) in Settings → AI polyp detection.';
      notifyListeners();
      return false;
    }
    loading = true;
    error = '';
    notifyListeners();
    try {
      await engine.load(f, fallbackSize: app.s.aiImgsz);
    } catch (e) {
      error = 'Could not load the AI model: ${e.toString().replaceFirst('Exception: ', '')}';
    }
    loading = false;
    notifyListeners();
    return engine.ready;
  }

  Future<void> setEnabled(bool on) async {
    if (on && !engine.ready && !await load()) {
      enabled = false;
      notifyListeners();
      return;
    }
    enabled = on;
    app.s.aiOn = on;
    app.store.saveSettings();
    _loop?.cancel();
    if (on) {
      _activeSince = DateTime.now().millisecondsSinceEpoch;
      _loop = Timer.periodic(Duration(milliseconds: 1000 ~/ app.s.aiMaxFps.clamp(1, 30)), (_) => _tick());
    } else {
      tracker.clear();
      _account();
      _save(force: true);
    }
    notifyListeners();
  }

  void toggle() => setEnabled(!enabled);

  Map<String, dynamic>? _log() {
    final p = app.cur;
    if (p == null) return null;
    p.ai['model'] = pth.basename(engine.modelPath);
    p.ai.putIfAbsent('alerts', () => 0);
    p.ai.putIfAbsent('alertsWithdrawal', () => 0);
    p.ai.putIfAbsent('activeSecs', () => 0.0);
    p.ai.putIfAbsent('events', () => <dynamic>[]);
    return p.ai;
  }

  bool _inWithdrawal() {
    final p = app.cur;
    return p != null && p.type == 'colon' && p.timers['cecum'] != null && p.timers['end'] == null;
  }

  void _onAlert(Track t) {
    final l = _log();
    if (l != null) {
      l['alerts'] = (l['alerts'] as int) + 1;
      t.withdrawal = _inWithdrawal();
      if (t.withdrawal) l['alertsWithdrawal'] = (l['alertsWithdrawal'] as int) + 1;
      _save(force: true);
    }
    if (app.s.aiBeep) SystemSound.play(SystemSoundType.alert);
    if (app.s.aiSnapshot) onSnapshot?.call(t);
  }

  void _onEnd(Track t) {
    final p = app.cur;
    if (p == null || p.ai.isEmpty) return;
    final ev = (p.ai['events'] as List);
    ev.add({'t': DateTime.now().millisecondsSinceEpoch, 'secs': ((t.last - t.first) / 100).round() / 10, 'conf': (t.maxConf * 100).round() / 100, 'withdrawal': t.withdrawal});
    if (ev.length > 500) ev.removeRange(0, ev.length - 500);
  }

  void _account() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final l = _log();
    if (l != null && _activeSince > 0) {
      l['activeSecs'] = (l['activeSecs'] as num) + (now - _activeSince).clamp(0, 5000) / 1000;
      final p = app.cur!;
      if (p.type == 'colon' && (l['activeSecs'] as num) >= 30 && p.f['cade'] != 'yes') {
        p.f['cade'] = 'yes';
        _save(force: true);
      }
    }
    _activeSince = enabled ? now : 0;
  }

  void _save({bool force = false}) {
    final p = app.cur, now = DateTime.now().millisecondsSinceEpoch;
    if (p == null || (!force && now - _lastSave < 5000)) return;
    _lastSave = now;
    app.store.save(p);
  }

  Future<void> _tick() async {
    if (!enabled || _busy) return;
    final id = app.cur?.id ?? '';
    if (id != _procId) {
      tracker.clear(); // alerts belong to the procedure that was open when they happened
      _procId = id;
    }
    _busy = true;
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      final f = grabber == null ? null : await grabber!();
      if (f == null) {
        tracker.update(const [], now);
      } else {
        frameW = f.w;
        frameH = f.h;
        final boxes = await engine.detect(f.rgba, f.w, f.h, conf: app.s.aiConf);
        tracker.minHits = app.s.aiMinHits;
        tracker.update(boxes, DateTime.now().millisecondsSinceEpoch);
        _stamps.add(DateTime.now().millisecondsSinceEpoch);
        while (_stamps.length > 2 && _stamps.last - _stamps.first > 2000) {
          _stamps.removeAt(0);
        }
        error = '';
      }
    } catch (e) {
      error = 'AI error: $e';
    }
    _account();
    _save();
    _busy = false;
    notifyListeners();
  }

  String statusLine() {
    if (loading) return 'Loading AI model…';
    if (error.isNotEmpty) return error;
    if (!engine.ready) return '';
    return 'Model ${pth.basename(engine.modelPath)} · input ${engine.size}×${engine.size} · ${engine.lastMs.toStringAsFixed(0)} ms per frame'
        '${enabled && fps > 0 ? ' · ${fps.toStringAsFixed(1)} fps' : ''}${source.isNotEmpty && enabled ? ' · frames from $source' : ''}';
  }

  @override
  void dispose() {
    _loop?.cancel();
    engine.close();
    super.dispose();
  }
}
