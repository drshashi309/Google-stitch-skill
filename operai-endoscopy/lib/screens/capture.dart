// Capture window (OT graphite theme): video is the hero, inspector on the right.
// Video comes from any UVC capture card (HDMI/SDI-to-USB) through Windows Media Foundation (camera_windows):
// stills are JPEG, recordings are H.264 MP4. Foot pedals that type a key work via the capture/record keys.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as pth;
import '../ai/cade_controller.dart';
import '../ai/cade_core.dart';
import '../app_state.dart';
import '../models.dart';
import '../schema.dart';
import '../theme.dart';
import '../widgets.dart';
import 'gallery.dart';

const resolutions = [('720p', '1280×720 (HD)'), ('1080p', '1920×1080 (Full HD)'), ('4k', '3840×2160 (4K)'), ('max', 'Highest the card offers')];

ResolutionPreset presetFor(String r) => switch (r) {
      '720p' => ResolutionPreset.high,
      '1080p' => ResolutionPreset.veryHigh,
      '4k' => ResolutionPreset.ultraHigh,
      _ => ResolutionPreset.max,
    };

class CaptureScreen extends StatefulWidget {
  final AppState app;
  const CaptureScreen(this.app, {super.key});
  @override
  State<CaptureScreen> createState() => CaptureScreenState();
}

class CaptureScreenState extends State<CaptureScreen> {
  List<CameraDescription> cams = [];
  CameraDescription? cam;
  CameraController? ctl;
  String? camError;
  bool starting = false, recording = false, flash = false, autoAdvance = true;
  DateTime? recStart;
  String tag = '';
  Timer? ticker;
  final _previewKey = GlobalKey();
  int _blackFrames = 0;
  bool _useStills = false;

  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    _listCameras();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
    app.ai.grabber = _grabFrame;
    app.ai.onSnapshot = (_) => capture(ai: true);
  }

  @override
  void dispose() {
    if (app.ai.grabber == _grabFrame) app.ai.grabber = null;
    app.ai.onSnapshot = null;
    ticker?.cancel();
    if (recording) unawaited(_stopRecording());
    ctl?.dispose();
    super.dispose();
  }

  Future<void> _listCameras() async {
    try {
      cams = await availableCameras();
      cam = cams.where((c) => c.name == app.s.cameraName).firstOrNull ?? cams.firstOrNull;
      camError = cams.isEmpty ? 'No video input found. Connect the capture card, then press Refresh.' : null;
    } catch (e) {
      camError = (Platform.isWindows || Platform.isMacOS)
          ? 'Could not list video inputs ($e). Check the capture card driver, then press Refresh.'
          : 'Live video capture runs on the Windows and Mac versions. On this computer you can add images from files.';
    }
    if (mounted) setState(() {});
  }

  Future<void> startVideo() async {
    if (cam == null) return;
    setState(() => starting = true);
    await ctl?.dispose();
    final s = app.s;
    final c = CameraController(cam!, presetFor(s.resolution), enableAudio: false, fps: s.fps, videoBitrate: s.videoMbps * 1000000);
    try {
      await c.initialize();
      ctl = c;
      camError = null;
      s.cameraName = cam!.name;
      app.store.saveSettings();
    } catch (e) {
      camError = 'Could not start video: $e';
      await c.dispose();
      ctl = null;
    }
    if (mounted) setState(() => starting = false);
  }

  bool _ready() {
    if (app.cur == null) {
      toast(context, 'Create or open a procedure first');
      return false;
    }
    if (ctl == null || !ctl!.value.isInitialized) {
      toast(context, 'Start the video first');
      return false;
    }
    return true;
  }

  /// A frame for the AI. Normally a downscaled copy of the live preview (fast, no disk writes). If the capture card's
  /// preview cannot be copied (frames come back black), it falls back to stills from the camera (slower).
  Future<Frame?> _grabFrame() async {
    final c = ctl;
    if (c == null || !c.value.isInitialized || !mounted) return null;
    if (!_useStills) {
      final ro = _previewKey.currentContext?.findRenderObject();
      if (ro is! RenderRepaintBoundary || !ro.hasSize || ro.size.width < 10) return null;
      final ratio = math.min(1.0, math.max(app.ai.engine.size, 320) / ro.size.width);
      final img = await ro.toImage(pixelRatio: ratio);
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final f = (rgba: bd!.buffer.asUint8List(), w: img.width, h: img.height);
      img.dispose();
      if (meanLuma(f.rgba) < 2) {
        if (++_blackFrames >= 15) {
          _useStills = true;
          app.ai.source = 'camera stills';
        }
        return null;
      }
      _blackFrames = 0;
      app.ai.source = 'preview';
      return f;
    }
    if (recording) return null; // stills would interrupt the recording on some cards
    final x = await c.takePicture();
    final file = File(x.path);
    final codec = await ui.instantiateImageCodec(await file.readAsBytes(), targetWidth: math.max(app.ai.engine.size, 320));
    final img = (await codec.getNextFrame()).image;
    final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final f = (rgba: bd!.buffer.asUint8List(), w: img.width, h: img.height);
    img.dispose();
    codec.dispose();
    unawaited(file.delete().catchError((_) => file));
    return f;
  }

  String _stamp() => DateTime.now().toIso8601String().substring(11, 19).replaceAll(':', '');

  Future<void> capture({bool ai = false}) async {
    if (ai ? (app.cur == null || ctl == null || !ctl!.value.isInitialized) : !_ready()) return;
    final p = app.cur!;
    try {
      final x = await ctl!.takePicture();
      final n = app.imgs.length + 1;
      final rel = app.store.importFile(p, 'images', x.path, '${n.toString().padLeft(3, '0')}_${_stamp()}${pth.extension(x.path).isEmpty ? '.jpg' : pth.extension(x.path)}');
      final size = ctl!.value.previewSize;
      app.addImage(ImageRec(
          procId: p.id, file: rel, tag: ai && landmarks[p.type]!.contains('Polyp') ? 'Polyp' : _tag(p), w: size?.width.toInt() ?? 0, h: size?.height.toInt() ?? 0,
          inReport: !ai && app.imgs.where((i) => i.inReport).length < app.s.reportImages));
      if (ai) {
        if (mounted) setState(() {});
      } else {
        _afterCapture(p);
      }
    } catch (e) {
      if (mounted) toast(context, 'Capture failed: $e');
    }
  }

  Future<void> addFromFiles() async {
    final p = app.cur;
    if (p == null) {
      toast(context, 'Create or open a procedure first');
      return;
    }
    final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'bmp']);
    for (final f in r.where((f) => f.path != null)) {
      final tmp = File(f.path!).copySync(pth.join(Directory.systemTemp.path, 'endo_${uid('T')}${pth.extension(f.path!)}'));
      final rel = app.store.importFile(p, 'images', tmp.path, '${(app.imgs.length + 1).toString().padLeft(3, '0')}_${pth.basename(f.path!)}');
      app.addImage(ImageRec(procId: p.id, file: rel, tag: _tag(p), inReport: app.imgs.where((i) => i.inReport).length < app.s.reportImages));
      _afterCapture(p);
    }
  }

  String _tag(Procedure p) => landmarks[p.type]!.contains(tag) ? tag : landmarks[p.type]!.first;

  void _afterCapture(Procedure p) {
    final l = landmarks[p.type]!;
    final i = l.indexOf(_tag(p));
    setState(() {
      flash = true;
      if (autoAdvance && i < l.length - 2) tag = l[i + 1];
    });
    Future.delayed(const Duration(milliseconds: 90), () => mounted ? setState(() => flash = false) : null);
  }

  Future<void> toggleRecord() async {
    if (recording) return _stopRecording();
    if (!_ready()) return;
    try {
      await ctl!.startVideoRecording();
      setState(() {
        recording = true;
        recStart = DateTime.now();
      });
    } catch (e) {
      if (mounted) toast(context, 'Recording failed: $e');
    }
  }

  Future<void> _stopRecording() async {
    final p = app.cur;
    try {
      final x = await ctl!.stopVideoRecording();
      final secs = DateTime.now().difference(recStart!).inSeconds;
      if (p != null) {
        final name = '${p.uhid}_${p.date}_${procTypes[p.type]!.short}_${_stamp()}${pth.extension(x.path).isEmpty ? '.mp4' : pth.extension(x.path)}'
            .replaceAll(RegExp(r'[^\w.\-]'), '_');
        final rel = app.store.importFile(p, 'videos', x.path, name);
        p.videos.add(VideoRec(file: rel, bytes: File(app.store.abs(rel)).lengthSync(), secs: secs, at: DateTime.now().toIso8601String()));
        app.changed(p);
        if (mounted) toast(context, 'Video saved: $name (${(p.videos.last.bytes / 1e6).toStringAsFixed(1)} MB)');
      }
    } catch (e) {
      if (mounted) toast(context, 'Could not save the video: $e');
    }
    if (mounted) setState(() => recording = false);
  }

  Future<void> pressTimer(String k) async {
    final p = app.cur!;
    if (p.timers[k] != null && !await confirmDialog(context, 'Reset this time to now?', ok: 'Reset')) return;
    p.timers[k] = DateTime.now().millisecondsSinceEpoch;
    applyTimers(p);
    app.changed(p);
  }

  String _mmss(int secs) => '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';

  String _overlay(Procedure p) {
    final t = p.timers;
    var line = '${p.uhid}  ${p.name}  ·  ${procTypes[p.type]!.short}  ·  ${p.endoscopist}';
    String run(String a, String l) => (t[a] != null && t['end'] == null)
        ? '\n$l ${_mmss((DateTime.now().millisecondsSinceEpoch - t[a]!) ~/ 1000)}'
        : '';
    if (p.type == 'colon') {
      line += t['cecum'] != null ? run('cecum', 'Withdrawal') : run('start', 'Insertion');
    } else {
      line += run('start', 'Procedure');
    }
    return line;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tok;
    final p = app.cur;
    final halo = [const Shadow(blurRadius: 4, color: Color(0xA6000000))];
    final video = Container(
      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12), border: Border.all(color: t.border)),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: (ctl?.value.isInitialized ?? false) ? ctl!.value.aspectRatio : 16 / 9,
        child: Stack(fit: StackFit.expand, children: [
          if (ctl != null && ctl!.value.isInitialized)
            RepaintBoundary(key: _previewKey, child: CameraPreview(ctl!))
          else
            Center(
                child: Padding(
              padding: const EdgeInsets.all(sp6),
              child: Text(camError ?? 'Choose the capture card and press "Start video".', textAlign: TextAlign.center, style: TextStyle(color: t.inkMuted, fontSize: 16)),
            )),
          IgnorePointer(
            child: ListenableBuilder(
              listenable: app.ai,
              builder: (context, _) => CustomPaint(painter: _BoxPainter(app.ai, app.s.aiShowConf)),
            ),
          ),
          Positioned(
            left: 12,
            top: 10,
            child: ListenableBuilder(
              listenable: app.ai,
              builder: (context, _) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: const Color(0x8C000000), borderRadius: BorderRadius.circular(10)),
                child: Text(
                  app.ai.enabled ? 'AI ON${app.ai.fps > 0 ? ' · ${app.ai.fps.toStringAsFixed(0)} fps' : ''} · alerts ${app.ai.alerts}' : 'AI off',
                  style: TextStyle(color: app.ai.enabled ? aiGreen : const Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          IgnorePointer(child: AnimatedOpacity(opacity: flash ? 0.7 : 0, duration: const Duration(milliseconds: 80), child: Container(color: Colors.white))),
          if (p != null)
            Positioned(
              left: 12,
              bottom: 10,
              child: Text(_overlay(p), style: TextStyle(color: Colors.white, fontSize: 14, fontFamily: monoFont, shadows: halo)),
            ),
          if (recording)
            Positioned(
              right: 14,
              top: 10,
              child: Row(children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: t.rec, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text('REC ${_mmss(DateTime.now().difference(recStart!).inSeconds)}',
                    style: TextStyle(color: t.rec, fontWeight: FontWeight.w700, fontFamily: monoFont, fontSize: 16, shadows: halo)),
              ]),
            ),
        ]),
      ),
    );

    final source = Panel(
      title: 'Video source',
      child: Wrap(spacing: sp3, runSpacing: sp3, crossAxisAlignment: WrapCrossAlignment.end, children: [
        LabeledField(
            'Capture card',
            SelectIn(cam?.name ?? '', cams.isEmpty ? [('', 'No video input')] : cams.map((c) => (c.name, c.name)).toList(), (v) => setState(() => cam = cams.where((c) => c.name == v).firstOrNull)),
            width: 320),
        LabeledField('Resolution', SelectIn(app.s.resolution, resolutions, (v) => setState(() => app.s.resolution = v)), width: 220),
        LabeledField('Frame rate', SelectIn('${app.s.fps}', const [('25', '25 fps'), ('30', '30 fps'), ('50', '50 fps'), ('60', '60 fps')], (v) => setState(() => app.s.fps = int.parse(v))), width: 120),
        FilledButton(onPressed: starting || cam == null ? null : startVideo, child: Text(ctl == null ? 'Start video' : 'Restart video')),
        OutlinedButton(onPressed: _listCameras, child: const Text('Refresh')),
        if (ctl?.value.previewSize != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('Receiving ${ctl!.value.previewSize!.width.toInt()}×${ctl!.value.previewSize!.height.toInt()}', style: TextStyle(color: t.inkMuted)),
          ),
      ]),
    );

    Widget inspector() {
      if (p == null) {
        return Panel(title: 'No procedure open', child: EmptyNote('Open a procedure from the Worklist, or create a new one.'));
      }
      final l = landmarks[p.type]!;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [TypeTag(p.type, procTypes[p.type]!.short), const SizedBox(width: sp2), Text(p.uhid, style: TextStyle(fontFamily: monoFont, color: t.ink, fontSize: 15))]),
            const SizedBox(height: 4),
            Text('${p.name}  ${p.age ?? ''} ${p.sex}', style: TextStyle(color: t.ink, fontWeight: FontWeight.w600)),
            Text('${p.endoscopist} · ${p.site} · ${p.date}${p.videos.isEmpty ? '' : ' · ${p.videos.length} video(s)'}', style: TextStyle(color: t.inkMuted, fontSize: 12)),
          ]),
        ),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LabeledField('Tag for next image', SelectIn(_tag(p), l.map((x) => (x, x)).toList(), (v) => setState(() => tag = v)), width: double.infinity),
            Row(children: [
              Checkbox(value: autoAdvance, onChanged: (v) => setState(() => autoAdvance = v ?? true)),
              Text('Move to next landmark after each image', style: TextStyle(color: t.inkMuted, fontSize: 12)),
            ]),
            const SizedBox(height: sp2),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, recordButton)),
                  onPressed: capture,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text('Capture  [${app.s.captureKey}]', style: const TextStyle(fontSize: 16)),
                ),
              ),
              const SizedBox(width: sp3),
              Tooltip(
                message: recording ? 'Stop recording [${app.s.recordKey}]' : 'Start recording [${app.s.recordKey}]',
                child: InkWell(
                  onTap: toggleRecord,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: recordButton,
                    height: recordButton,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.rec, width: 3), color: recording ? t.rec : Colors.transparent),
                    child: Center(
                      child: recording
                          ? Container(width: 22, height: 22, decoration: BoxDecoration(color: t.onRec, borderRadius: BorderRadius.circular(4)))
                          : Container(width: 30, height: 30, decoration: BoxDecoration(color: t.rec, shape: BoxShape.circle)),
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: sp3),
            ListenableBuilder(
              listenable: app.ai,
              builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                app.ai.enabled
                    ? FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xFF137A3D), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                        onPressed: app.ai.toggle,
                        icon: const Icon(Icons.center_focus_strong_outlined),
                        label: Text('AI polyp detection ON  [${app.s.aiKey}]'))
                    : OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                        onPressed: app.ai.loading ? null : app.ai.toggle,
                        icon: const Icon(Icons.center_focus_weak_outlined),
                        label: Text('AI polyp detection OFF  [${app.s.aiKey}]')),
                if (app.ai.statusLine().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(app.ai.statusLine(), style: TextStyle(color: app.ai.error.isNotEmpty ? t.danger : t.inkMuted, fontSize: 12)),
                  ),
              ]),
            ),
            const SizedBox(height: sp2),
            TextButton.icon(onPressed: addFromFiles, icon: const Icon(Icons.add_photo_alternate_outlined, size: 18), label: const Text('Add images from files')),
          ]),
        ),
        Panel(
          title: 'Timers',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: sp2, runSpacing: sp2, children: [
              for (final (k, l) in timerDefs[p.type]!)
                SizedBox(
                  width: 136,
                  child: p.timers[k] != null
                      ? FilledButton.tonal(
                          onPressed: () => pressTimer(k),
                          child: Text('$l\n${DateTime.fromMillisecondsSinceEpoch(p.timers[k]!).toString().substring(11, 19)}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)))
                      : OutlinedButton(onPressed: () => pressTimer(k), child: Text(l, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                ),
            ]),
            const SizedBox(height: sp2),
            if (p.type == 'colon' && p.f['withdrawal_min'] != null) Text('Withdrawal time: ${p.f['withdrawal_min']} min', style: TextStyle(color: t.ink, fontWeight: FontWeight.w600)),
            if (p.type == 'egd' && p.f['inspection_min'] != null) Text('Inspection time: ${p.f['inspection_min']} min', style: TextStyle(color: t.ink, fontWeight: FontWeight.w600)),
            if (p.type == 'ercp' && p.f['cannulation_min'] != null) Text('Time to deep cannulation: ${p.f['cannulation_min']} min', style: TextStyle(color: t.ink, fontWeight: FontWeight.w600)),
          ]),
        ),
        Panel(
          title: 'Images (${app.imgs.length})',
          actions: [TextButton(onPressed: () => app.go(Screen.report), child: const Text('Go to report'))],
          child: Gallery(app, compact: true),
        ),
      ]);
    }

    return Container(
      color: t.surface100,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 1100;
        final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [video, const SizedBox(height: sp5), source]);
        return wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: SingleChildScrollView(padding: const EdgeInsets.all(sp5), child: left)),
                SizedBox(width: 380, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(0, sp5, sp5, sp5), child: inspector())),
              ])
            : ListView(padding: const EdgeInsets.all(sp5), children: [left, const SizedBox(height: sp5), inspector()]);
      }),
    );
  }
}

const aiGreen = Color(0xFF22E06B);

/// Green boxes around suspected polyps. Box coordinates are in AI-frame pixels; the frame has the preview's aspect.
class _BoxPainter extends CustomPainter {
  final CadeController ai;
  final bool showConf;
  _BoxPainter(this.ai, this.showConf) : super(repaint: ai);

  @override
  void paint(Canvas canvas, Size size) {
    if (!ai.enabled || ai.frameW == 0) return;
    final sx = size.width / ai.frameW, sy = size.height / ai.frameH;
    final now = DateTime.now().millisecondsSinceEpoch;
    final pen = Paint()
      ..color = aiGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final shadow = Paint()
      ..color = const Color(0x99000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    for (final Track t in ai.tracker.visible(now)) {
      final r = RRect.fromRectAndRadius(Rect.fromLTRB(t.box.x1 * sx - 4, t.box.y1 * sy - 4, t.box.x2 * sx + 4, t.box.y2 * sy + 4), const Radius.circular(6));
      canvas.drawRRect(r, shadow);
      canvas.drawRRect(r, pen);
      if (showConf) {
        final tp = TextPainter(text: TextSpan(text: '${(t.conf * 100).round()}%', style: const TextStyle(color: aiGreen, fontSize: 12, fontWeight: FontWeight.w700)), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(r.left + 3, r.top - 16 < 0 ? r.bottom + 2 : r.top - 16));
      }
    }
  }

  @override
  bool shouldRepaint(_BoxPainter old) => true;
}
