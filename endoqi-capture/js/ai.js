/* EndoQI Capture - AI polyp detection (computer-aided detection, CADe).
   Runs a YOLO-style ONNX object-detection model in the browser with ONNX Runtime Web (WebGPU, else WebAssembly).
   Nothing leaves this computer. The model is trained separately (see ai-training/) and loaded in Settings.

   NOT a certified medical device. It is a second pair of eyes: every finding must be judged by the endoscopist. */
"use strict";

const AI = (() => {
  const st = {
    session: null, inputName: "", outputName: "", size: 640, backend: "", modelName: "", modelSize: 0, format: "",
    enabled: false, busy: false, loading: null, err: "", loopTimer: 0,
    tracks: [], nextId: 1, lastRun: 0, fpsHist: [], msHist: [], frames: 0,
    canvas: null, ctx: null, overlay: null, octx: null, chip: null,
    activeSince: 0, audio: null
  };

  /* ---------- settings (stored with the other app settings) ---------- */
  const DEF = { aiEnabled: false, aiConf: 0.35, aiIou: 0.45, aiImgsz: 640, aiMaxFps: 15, aiBackend: "auto", aiMinHits: 2, aiHoldMs: 350,
    aiBeep: false, aiSnapshot: false, aiShowConf: false, aiKey: "F7", aiColor: "#22e06b" };
  const cfg = k => (S[k] === undefined ? DEF[k] : S[k]);

  /* ---------- model storage: IndexedDB "models" store, else models/polyp.onnx next to index.html ---------- */
  async function storedModel() {
    try { const m = await DB.get("models", "cade"); if (m && m.bytes) return m; } catch (e) { }
    try {
      const r = await fetch("models/polyp.onnx", { cache: "no-cache" });
      if (r.ok) { const b = await r.arrayBuffer(); if (b.byteLength > 1000) return { name: "models/polyp.onnx", size: b.byteLength, bytes: b, builtin: true }; }
    } catch (e) { }
    return null;
  }
  async function saveModelFile(file) {
    const bytes = await file.arrayBuffer();
    await DB.put("models", { id: "cade", name: file.name, size: bytes.byteLength, bytes, added: Date.now() });
    st.session = null; return load(true);
  }
  async function removeModel() { await DB.del("models", "cade"); st.session = null; st.modelName = ""; status(); return load(true); }

  /* ---------- load the ONNX session ---------- */
  function load(force) {
    if (st.loading && !force) return st.loading;
    st.loading = (async () => {
      st.err = ""; status("Loading AI model…");
      if (!window.ort) { st.err = "AI runtime missing (vendor/ort/ort.min.js)."; status(); return false; }
      const m = await storedModel();
      if (!m) { st.session = null; st.err = "No AI model loaded. Add a polyp model (.onnx) in Settings → AI polyp detection."; status(); return false; }
      ort.env.wasm.wasmPaths = new URL("vendor/ort/", location.href).href;
      ort.env.wasm.numThreads = self.crossOriginIsolated ? Math.max(1, Math.min(4, (navigator.hardwareConcurrency || 2) - 1)) : 1;
      ort.env.logLevel = "error";
      const want = cfg("aiBackend"), tries = want === "auto" ? (navigator.gpu ? ["webgpu", "wasm"] : ["wasm"]) : [want];
      let lastErr = null;
      for (const ep of tries) {
        try {
          const sess = await ort.InferenceSession.create(new Uint8Array(m.bytes), { executionProviders: [ep], graphOptimizationLevel: "all" });
          st.session = sess; st.backend = ep; st.inputName = sess.inputNames[0]; st.outputName = sess.outputNames[0];
          st.modelName = m.name; st.modelSize = m.size;
          const meta = sess.inputMetadata && sess.inputMetadata[0], shp = meta && meta.shape;
          st.size = shp && typeof shp[2] === "number" && shp[2] > 0 ? shp[2] : (+cfg("aiImgsz") || 640);
          const t0 = performance.now();
          const out = await sess.run({ [st.inputName]: new ort.Tensor("float32", new Float32Array(3 * st.size * st.size).fill(0.45), [1, 3, st.size, st.size]) });
          const o = out[st.outputName]; st.format = describe(o.dims); disposeOut(out);
          if (!st.format) throw new Error(`Unsupported model output shape [${o.dims.join(", ")}]. Export a YOLO detection model to ONNX (see ai-training/README.md).`);
          st.msHist = [performance.now() - t0];
          status(); return true;
        } catch (e) { lastErr = e; st.session = null; }
      }
      st.err = "Could not load the AI model: " + (lastErr && lastErr.message || lastErr); status(); return false;
    })();
    return st.loading;
  }
  function disposeOut(out) { for (const k in out) try { out[k].dispose && out[k].dispose(); } catch (e) { } }
  // Supported outputs: YOLOv5u/v8/v11/12 [1, 4+nc, N] (cx,cy,w,h + class scores); the same transposed [1, N, 4+nc];
  // and end-to-end / NMS-included models (YOLOv10, YOLO26, exported with nms=True) [1, N, 6] (x1,y1,x2,y2,score,class).
  function describe(d) {
    if (d.length !== 3) return "";
    if (d[1] >= 5 && d[1] < d[2]) return "yolo-cf";
    if (d[2] === 6 && d[1] <= 1000) return "e2e";
    if (d[2] >= 5 && d[2] < d[1]) return "yolo-cl";
    return "";
  }

  /* ---------- pre-processing: letterbox video frame into size×size, RGB, 0..1, CHW ---------- */
  function preprocess(video) {
    const s = st.size, vw = video.videoWidth, vh = video.videoHeight;
    if (!st.canvas || st.canvas.width !== s) { st.canvas = document.createElement("canvas"); st.canvas.width = st.canvas.height = s; st.ctx = st.canvas.getContext("2d", { willReadFrequently: true }); }
    const r = Math.min(s / vw, s / vh), nw = Math.round(vw * r), nh = Math.round(vh * r), px = Math.floor((s - nw) / 2), py = Math.floor((s - nh) / 2);
    const c = st.ctx; c.fillStyle = "rgb(114,114,114)"; c.fillRect(0, 0, s, s); c.drawImage(video, 0, 0, vw, vh, px, py, nw, nh);
    const d = c.getImageData(0, 0, s, s).data, n = s * s, f = new Float32Array(3 * n);
    for (let i = 0, j = 0; i < n; i++, j += 4) { f[i] = d[j] / 255; f[n + i] = d[j + 1] / 255; f[2 * n + i] = d[j + 2] / 255; }
    return { tensor: new ort.Tensor("float32", f, [1, 3, s, s]), r, px, py, vw, vh };
  }

  /* ---------- post-processing ---------- */
  function decode(o, lb) {
    const d = o.dims, a = o.data, thr = +cfg("aiConf"), dets = [];
    const add = (x1, y1, x2, y2, sc) => {
      x1 = (x1 - lb.px) / lb.r; x2 = (x2 - lb.px) / lb.r; y1 = (y1 - lb.py) / lb.r; y2 = (y2 - lb.py) / lb.r;
      x1 = Math.max(0, x1); y1 = Math.max(0, y1); x2 = Math.min(lb.vw, x2); y2 = Math.min(lb.vh, y2);
      if (x2 - x1 > 4 && y2 - y1 > 4) dets.push({ x1, y1, x2, y2, s: sc });
    };
    if (st.format === "yolo-cf") {
      const C = d[1], N = d[2];
      for (let i = 0; i < N; i++) {
        let b = 0; for (let c = 4; c < C; c++) { const v = a[c * N + i]; if (v > b) b = v; }
        if (b >= thr) { const cx = a[i], cy = a[N + i], w = a[2 * N + i], h = a[3 * N + i]; add(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2, b); }
      }
    } else if (st.format === "yolo-cl") {
      const N = d[1], C = d[2];
      for (let i = 0; i < N; i++) {
        const o0 = i * C; let b = 0; for (let c = 4; c < C; c++) if (a[o0 + c] > b) b = a[o0 + c];
        if (b >= thr) { const cx = a[o0], cy = a[o0 + 1], w = a[o0 + 2], h = a[o0 + 3]; add(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2, b); }
      }
    } else if (st.format === "e2e") {
      for (let i = 0; i < d[1]; i++) { const o0 = i * 6; if (a[o0 + 4] >= thr) add(a[o0], a[o0 + 1], a[o0 + 2], a[o0 + 3], a[o0 + 4]); }
      return dets;
    }
    return nms(dets, +cfg("aiIou"));
  }
  const iou = (p, q) => { const w = Math.min(p.x2, q.x2) - Math.max(p.x1, q.x1), h = Math.min(p.y2, q.y2) - Math.max(p.y1, q.y1); if (w <= 0 || h <= 0) return 0; const i = w * h; return i / ((p.x2 - p.x1) * (p.y2 - p.y1) + (q.x2 - q.x1) * (q.y2 - q.y1) - i); };
  function nms(dets, thr) {
    dets.sort((p, q) => q.s - p.s); const keep = [];
    for (const d of dets) { if (keep.every(k => iou(k, d) < thr)) keep.push(d); if (keep.length >= 20) break; }
    return keep;
  }

  /* ---------- tracking: a box must be seen in ≥ minHits frames before it is shown (fewer flickering false alarms),
     and stays on screen briefly after the last hit (steadier display). Each confirmed track = one "AI alert". ---------- */
  function track(dets, now) {
    const used = new Set();
    for (const t of st.tracks) {
      let best = -1, bi = 0.15;
      dets.forEach((d, i) => { if (!used.has(i)) { const v = iou(t.box, d); if (v > bi) { bi = v; best = i; } } });
      if (best >= 0) {
        const d = dets[best]; used.add(best); const k = 0.55;
        t.box = { x1: t.box.x1 + (d.x1 - t.box.x1) * k, y1: t.box.y1 + (d.y1 - t.box.y1) * k, x2: t.box.x2 + (d.x2 - t.box.x2) * k, y2: t.box.y2 + (d.y2 - t.box.y2) * k };
        t.hits++; t.last = now; t.conf = d.s; t.maxConf = Math.max(t.maxConf, d.s);
        if (!t.confirmed && t.hits >= +cfg("aiMinHits")) { t.confirmed = true; t.confirmedAt = now; onAlert(t); }
      }
    }
    dets.forEach((d, i) => { if (!used.has(i)) st.tracks.push({ id: st.nextId++, box: { ...d }, hits: 1, first: now, last: now, conf: d.s, maxConf: d.s, confirmed: +cfg("aiMinHits") <= 1 }); });
    for (const t of st.tracks) if (t.confirmed && !t.confirmedAt) { t.confirmedAt = now; onAlert(t); }
    const gone = st.tracks.filter(t => now - t.last > Math.max(700, 2 * +cfg("aiHoldMs")));
    for (const t of gone) if (t.confirmed) endAlert(t);
    st.tracks = st.tracks.filter(t => !gone.includes(t));
  }
  function procLog() {
    if (!CUR) return null;
    if (!CUR.ai) CUR.ai = { used: true, model: st.modelName, backend: st.backend, alerts: 0, alertsWithdrawal: 0, activeSecs: 0, events: [] };
    CUR.ai.model = st.modelName; CUR.ai.backend = st.backend;
    return CUR.ai;
  }
  const inWithdrawal = () => CUR && CUR.type === "colon" && CUR.timers.cecum && !CUR.timers.end;
  function onAlert(t) {
    const L = procLog();
    if (L) { L.alerts++; t.withdrawal = !!inWithdrawal(); if (t.withdrawal) L.alertsWithdrawal++; saveCur(); }
    if (cfg("aiBeep")) beep();
    if (cfg("aiSnapshot") && CUR && typeof captureImage === "function") captureImage({ tag: "Polyp", ai: true, conf: t.conf, quiet: true });
  }
  function endAlert(t) {
    const L = CUR && CUR.ai; if (!L) return;
    L.events.push({ t: Math.round(t.confirmedAt + performance.timeOrigin), secs: Math.round((t.last - t.first) / 100) / 10, conf: Math.round(t.maxConf * 100) / 100, withdrawal: !!t.withdrawal });
    if (L.events.length > 500) L.events.splice(0, L.events.length - 500);
    saveCur();
  }
  function beep() {
    try {
      st.audio = st.audio || new AudioContext(); const a = st.audio, o = a.createOscillator(), g = a.createGain();
      o.frequency.value = 880; g.gain.setValueAtTime(0.0001, a.currentTime); g.gain.exponentialRampToValueAtTime(0.15, a.currentTime + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, a.currentTime + 0.12);
      o.connect(g).connect(a.destination); o.start(); o.stop(a.currentTime + 0.13);
    } catch (e) { }
  }

  /* ---------- drawing on a canvas laid over the video (object-fit: contain) ---------- */
  function draw(now) {
    const v = $("video"), cv = st.overlay; if (!cv) return;
    const W = cv.clientWidth, H = cv.clientHeight, dpr = window.devicePixelRatio || 1;
    if (cv.width !== Math.round(W * dpr) || cv.height !== Math.round(H * dpr)) { cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); }
    const c = st.octx; c.setTransform(dpr, 0, 0, dpr, 0, 0); c.clearRect(0, 0, W, H);
    if (!st.enabled || !v.videoWidth) return;
    const r = Math.min(W / v.videoWidth, H / v.videoHeight), ox = (W - v.videoWidth * r) / 2, oy = (H - v.videoHeight * r) / 2;
    const hold = +cfg("aiHoldMs"), col = cfg("aiColor");
    for (const t of st.tracks) {
      if (!t.confirmed || now - t.last > hold) continue;
      const pad = 4, x = ox + t.box.x1 * r - pad, y = oy + t.box.y1 * r - pad, w = (t.box.x2 - t.box.x1) * r + 2 * pad, h = (t.box.y2 - t.box.y1) * r + 2 * pad;
      c.lineWidth = 3; c.strokeStyle = col; c.shadowColor = "rgba(0,0,0,.6)"; c.shadowBlur = 3;
      c.beginPath(); c.roundRect ? c.roundRect(x, y, w, h, 6) : c.rect(x, y, w, h); c.stroke();
      if (cfg("aiShowConf")) { c.shadowBlur = 0; c.font = "bold 12px Segoe UI,Arial"; c.fillStyle = col; c.fillText(Math.round(t.conf * 100) + "%", x + 3, y - 5 < 10 ? y + h + 13 : y - 5); }
    }
  }

  /* ---------- main loop ---------- */
  function videoReady() { const v = $("video"); return v && v.videoWidth > 0 && v.readyState >= 2 && !v.paused && !v.ended; }
  async function step() {
    st.loopTimer = 0;
    if (!st.enabled) return;
    const now = performance.now(), gap = 1000 / Math.max(1, +cfg("aiMaxFps"));
    if (st.session && !st.busy && videoReady() && now - st.lastRun >= gap) {
      st.busy = true; st.lastRun = now;
      try {
        const lb = preprocess($("video")), t0 = performance.now();
        const out = await st.session.run({ [st.inputName]: lb.tensor });
        const dets = decode(out[st.outputName], lb); disposeOut(out);
        st.msHist.push(performance.now() - t0); if (st.msHist.length > 20) st.msHist.shift();
        st.fpsHist.push(performance.now()); while (st.fpsHist.length && performance.now() - st.fpsHist[0] > 2000) st.fpsHist.shift();
        st.frames++; track(dets, performance.now());
      } catch (e) { st.err = "AI error: " + e.message; console.error(e); }
      st.busy = false;
    } else if (!videoReady()) { track([], now); }
    draw(performance.now());
    if (st.enabled && CUR) {
      const L = procLog(), t = Date.now();
      if (st.activeSince) L.activeSecs = (L.activeSecs || 0) + Math.min(5000, t - st.activeSince) / 1000;   // unrounded; shown rounded
      st.activeSince = t;
      if (CUR.type === "colon" && L.activeSecs >= 30 && CUR.f.cade !== "yes") { CUR.f.cade = "yes"; saveCur(); }
      if (t - (st.lastSave || 0) > 5000) { st.lastSave = t; saveCur(); }
    }
    st.loopTimer = requestAnimationFrame(step);
  }
  async function setEnabled(on) {
    st.enabled = !!on; S.aiEnabled = st.enabled; Settings.save(S);
    if (st.enabled) {
      if (!st.session) await load();
      if (!st.session) { st.enabled = false; S.aiEnabled = false; Settings.save(S); toast(st.err || "AI model not available"); status(); return; }
      st.activeSince = Date.now(); if (!st.loopTimer) st.loopTimer = requestAnimationFrame(step);
      if (CUR && CUR.type !== "colon") toast("Note: the AI model is trained for colonoscopy polyps.");
    } else {
      for (const t of st.tracks) if (t.confirmed) endAlert(t);
      if (CUR && CUR.ai) saveCur();
      st.tracks = []; st.activeSince = 0; if (st.loopTimer) cancelAnimationFrame(st.loopTimer); st.loopTimer = 0; draw(0);
    }
    status();
  }
  // Called when the open procedure changes, so alerts are counted against the right patient.
  function procChanged() { for (const t of st.tracks) if (t.confirmed) endAlert(t); st.tracks = []; st.activeSince = st.enabled ? Date.now() : 0; }

  /* ---------- status display ---------- */
  function status(msg) {
    const fps = st.fpsHist.length > 1 ? (st.fpsHist.length - 1) / ((st.fpsHist[st.fpsHist.length - 1] - st.fpsHist[0]) / 1000) : 0;
    const ms = st.msHist.length ? st.msHist.reduce((a, b) => a + b, 0) / st.msHist.length : 0;
    const be = st.backend === "webgpu" ? "GPU" : st.backend === "wasm" ? "CPU" : "";
    if (st.chip) {
      st.chip.className = "aichip " + (st.enabled ? "on" : "off");
      st.chip.textContent = st.enabled ? `AI ON · ${be}${fps ? " · " + fps.toFixed(0) + " fps" : ""}${CUR && CUR.ai ? " · alerts " + CUR.ai.alerts : ""}` : "AI off";
    }
    const b = $("btnAI"); if (b) { b.classList.toggle("on", st.enabled); b.innerHTML = `${st.enabled ? "AI detection ON" : "AI detection OFF"} <kbd>${esc(cfg("aiKey"))}</kbd>`; }
    const info = $("aiInfo");
    if (info) info.innerHTML = msg ? esc(msg) : st.err ? `<span style="color:var(--red)">${esc(st.err)}</span>` :
      st.session ? `Model <b>${esc(st.modelName)}</b> (${(st.modelSize / 1e6).toFixed(1)} MB) · input ${st.size}×${st.size} · ${be === "GPU" ? "graphics card (WebGPU)" : "processor (WebAssembly" + (ort.env.wasm.numThreads > 1 ? ", " + ort.env.wasm.numThreads + " threads" : ", 1 thread") + ")"} · ${ms.toFixed(0)} ms per frame${fps ? " · " + fps.toFixed(1) + " fps" : ""}` : "";
    const sInfo = $("sAiModel"); if (sInfo) sInfo.innerHTML = $("aiInfo") ? $("aiInfo").innerHTML : "";
  }

  function init() {
    st.overlay = $("aiCanvas"); st.octx = st.overlay.getContext("2d"); st.chip = $("aiChip");
    setInterval(() => status(), 1000);
    status();
    if (cfg("aiEnabled")) setEnabled(true); else load();
  }

  return { init, load, setEnabled, toggle: () => setEnabled(!st.enabled), saveModelFile, removeModel, procChanged, status, cfg, DEF,
    get enabled() { return st.enabled; }, get ready() { return !!st.session; } };
})();
