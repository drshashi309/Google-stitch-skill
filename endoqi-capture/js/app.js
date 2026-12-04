/* EndoQI Capture - application logic */
"use strict";
let S = Settings.load();
let PROCS = [];          // all procedures in memory
let CUR = null;          // current procedure object
let IMGS = [];           // images of current procedure {id, procId, blob, tag, ts, inReport, w, h}
const URLS = new Map();  // image id -> object URL

/* ============================ utils ============================ */
const $ = id => document.getElementById(id);
const esc = s => String(s == null ? "" : s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const today = () => { const d = new Date(); return new Date(d - d.getTimezoneOffset() * 6e4).toISOString().slice(0, 10); };
const nowTime = () => new Date().toTimeString().slice(0, 5);
const uid = p => p + Date.now().toString(36).toUpperCase() + Math.random().toString(36).slice(2, 6).toUpperCase();
const addMonths = (iso, n) => { const d = new Date(iso + "T00:00:00Z"); d.setUTCMonth(d.getUTCMonth() + n); return d.toISOString().slice(0, 10); };
const addDays = (iso, n) => { const d = new Date(iso + "T00:00:00Z"); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); };
function toast(m) { const t = $("toast"); t.textContent = m; t.classList.add("show"); clearTimeout(t._h); t._h = setTimeout(() => t.classList.remove("show"), 2600); }
function download(name, data, type) { const b = data instanceof Blob ? data : new Blob([data], { type: type || "text/csv" }); const a = document.createElement("a"); a.href = URL.createObjectURL(b); a.download = name; document.body.appendChild(a); a.click(); setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000); }
function csv(rows, cols) { const q = v => { v = v == null ? "" : String(v); return /[",\n]/.test(v) ? '"' + v.replace(/"/g, '""') + '"' : v; }; return [cols.join(",")].concat(rows.map(r => cols.map(c => q(r[c])).join(","))).join("\r\n"); }
function wilson(x, n) { if (!n) return [null, null]; const z = 1.96, p = x / n, d = 1 + z * z / n, c = p + z * z / (2 * n), h = z * Math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)); return [(c - h) / d, (c + h) / d]; }
const tagStyle = t => `background:${PROC_TYPES[t].color}`;
let saveTimer = null;
function saveCur(now) { if (!CUR) return; CUR.updated = Date.now(); clearTimeout(saveTimer); const p = CUR; if (now) return DB.put("procedures", p); saveTimer = setTimeout(() => DB.put("procedures", p), 300); }
function tgt(type, q) { const o = (S.targets[type] || {})[q.k]; return o || q.t; }

/* ============================ navigation ============================ */
function showTab(t) {
  document.querySelectorAll("#nav button").forEach(b => b.classList.toggle("active", b.dataset.tab === t));
  document.querySelectorAll("main section").forEach(s => s.classList.toggle("active", s.id === t));
  if (t === "worklist") renderWorklist();
  if (t === "capture") renderCapture();
  if (t === "report") renderReport();
  if (t === "followup") renderFollowup();
  if (t === "quality") renderQuality();
  if (t === "settings") renderSettings();
}
async function openProc(id, tab) {
  saveCur(true);
  const prev = CUR; CUR = PROCS.find(p => p.id === id) || null;
  if (prev !== CUR) AI.procChanged();
  IMGS = CUR ? (await DB.imagesFor(CUR.id)).sort((a, b) => a.ts - b.ts) : [];
  for (const im of IMGS) if (!URLS.has(im.id)) URLS.set(im.id, URL.createObjectURL(im.blob));
  updateHeader();
  if (tab) showTab(tab);
}
function updateHeader() {
  $("hdrInfo").textContent = (S.hospital || "Set hospital name in Settings") + (CUR ? ` · Current: ${PROC_TYPES[CUR.type].short} – ${CUR.uhid} ${CUR.name || ""}` : "");
  const due = fuDue().d24.length + fuDue().d30.length; $("fuBadge").textContent = due || "";
}

/* ============================ worklist ============================ */
function renderWorklist() {
  const ty = $("wlType").value, st = $("wlSite").value, ss = $("wlStatus").value, q = $("wlSearch").value.toLowerCase();
  let rows = PROCS.slice().sort((a, b) => (b.date + (b.time || "")).localeCompare(a.date + (a.time || "")));
  rows = rows.filter(p => (!ty || p.type === ty) && (!st || p.site === st) && (!ss || p.status === ss) && (!q || [p.uhid, p.name, p.endoscopist].join(" ").toLowerCase().includes(q)));
  const shown = rows.slice(0, 400);
  $("wlTable").innerHTML = rows.length ? `<table><thead><tr><th>Date</th><th>Type</th><th>Patient</th><th>Age/Sex</th><th>Endoscopist</th><th>Centre</th><th>Indication</th><th>Status</th><th>AE</th><th></th></tr></thead><tbody>${shown.map(p => {
    const ind = (PROC_FIELDS[p.type].find(x => x.k === "indication").o.find(o => o[0] === p.f.indication) || ["", ""])[1];
    return `<tr><td>${esc(p.date)} ${esc(p.time || "")}</td><td><span class="tag" style="${tagStyle(p.type)}">${PROC_TYPES[p.type].short}</span></td><td>${esc(p.uhid)}<br><span class="help">${esc(p.name || "")}</span></td><td>${esc(p.age)} ${esc(p.sex)}</td><td>${esc(p.endoscopist)}</td><td>${esc(p.site)}</td><td>${esc(ind)}</td><td><span class="pill ${p.status}">${p.status}</span></td><td>${(p.aes || []).length ? "⚠ " + p.aes.map(a => esc(a.agree + (a.econ ? "-" + a.econ : ""))).join(", ") : ""}</td>
    <td style="white-space:nowrap"><button class="btn sm sec" data-cap="${p.id}">Capture</button> <button class="btn sm sec" data-rep="${p.id}">Report</button> <button class="btn sm sec" data-prt="${p.id}">Print</button> <button class="btn sm danger" data-del="${p.id}">✕</button></td></tr>`;
  }).join("")}</tbody></table>${rows.length > 400 ? `<p class="help">Showing 400 of ${rows.length}; use the filters.</p>` : ""}` : `<p class="help">No procedures yet. Click <b>+ New procedure</b>, or load demo data in Settings.</p>`;
}
function newProcDialog() {
  const fm = $("newForm");
  fm.type.innerHTML = Object.entries(PROC_TYPES).map(([k, v]) => `<option value="${k}">${esc(v.name)}</option>`).join("");
  fm.site.innerHTML = S.sites.map(s => `<option>${esc(s)}</option>`).join("");
  fm.reset(); fm.date.value = today(); fm.time.value = nowTime();
  if (CUR) { fm.site.value = CUR.site; fm.endoscopist.value = CUR.endoscopist; fm.type.value = CUR.type; }
  else if (S.endoscopists[0]) fm.endoscopist.value = S.endoscopists[0];
  $("dlgNew").showModal();
}
async function createProc(fd, go) {
  const p = { id: uid("P"), type: fd.type, site: fd.site, endoscopist: fd.endoscopist.trim(), assistant: fd.assistant, date: fd.date, time: fd.time, uhid: fd.uhid.trim(), name: fd.name.trim(), age: fd.age === "" ? "" : +fd.age, sex: fd.sex, phone: fd.phone, referrer: fd.referrer, f: {}, timers: {}, status: "draft", aes: [], fu24: {}, fu30: {}, videos: [], created: Date.now() };
  PROCS.push(p); await DB.put("procedures", p);
  if (p.endoscopist && !S.endoscopists.includes(p.endoscopist)) { S.endoscopists.push(p.endoscopist); Settings.save(S); fillLists(); }
  await openProc(p.id, go === "capture" ? "capture" : "report");
}

/* ============================ capture ============================ */
const CAP = { stream: null, rec: null, chunks: [], recStart: 0, dir: null, file: null };
async function listDevices() {
  try {
    const devs = (await navigator.mediaDevices.enumerateDevices()).filter(d => d.kind === "videoinput");
    const cur = $("capDevice").value;
    $("capDevice").innerHTML = devs.map((d, i) => `<option value="${d.deviceId}">${esc(d.label || "Video input " + (i + 1))}</option>`).join("") || `<option value="">No video input found</option>`;
    if (cur && devs.some(d => d.deviceId === cur)) $("capDevice").value = cur;
    else { const saved = localStorage.getItem("endoqi.device"); if (saved && devs.some(d => d.deviceId === saved)) $("capDevice").value = saved; }
  } catch (e) { $("capDevice").innerHTML = `<option value="">Camera API unavailable</option>`; }
}
async function startVideo() {
  if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) { alert("This browser cannot access video devices. Use Chrome or Edge, opened via start-endoqi (localhost) or directly from the file."); return; }
  stopVideo();
  const [w, h] = $("capRes").value.split("x").map(Number), fps = +$("capFps").value, dev = $("capDevice").value;
  try {
    CAP.stream = await navigator.mediaDevices.getUserMedia({ audio: false, video: { deviceId: dev ? { exact: dev } : undefined, width: { ideal: w }, height: { ideal: h }, frameRate: { ideal: fps } } });
  } catch (e) { alert("Could not start video: " + e.message); return; }
  const vid = $("video"); vid.removeAttribute("src"); vid.controls = false; vid.loop = false; CAP.file = null;
  vid.srcObject = CAP.stream; $("noVideo").style.display = "none";
  const st = CAP.stream.getVideoTracks()[0].getSettings();
  $("capActual").textContent = `Receiving ${st.width}×${st.height} @ ${Math.round(st.frameRate || fps)} fps` + (st.width < w ? " (device gives less than requested)" : "");
  if (dev) localStorage.setItem("endoqi.device", dev);
  await listDevices();
}
function stopVideo() { if (CAP.stream) { CAP.stream.getTracks().forEach(t => t.stop()); CAP.stream = null; } }
// Play a recorded video file (retrospective review, teaching, or testing the AI without a live scope).
function openVideoFile(file) {
  if (!file) return;
  if (CAP.rec) { toast("Stop recording first"); return; }
  stopVideo();
  const v = $("video"); if (CAP.file) URL.revokeObjectURL(v.src);
  v.srcObject = null; v.src = URL.createObjectURL(file); v.controls = true; v.muted = true; CAP.file = file.name;
  $("noVideo").style.display = "none";
  v.onloadedmetadata = () => { $("capActual").textContent = `File: ${file.name} (${v.videoWidth}×${v.videoHeight}, ${Math.round(v.duration)} s)`; };
  v.play().catch(() => { });
}
const hasVideo = () => !!(CAP.stream || CAP.file);
async function captureImage(opt) {
  opt = opt && opt.tag ? opt : {};   // called from buttons/keys (no options) or by the AI module ({tag, ai, conf, quiet})
  if (!CUR) { if (!opt.quiet) toast("Create or open a procedure first"); return; }
  const v = $("video"); if (!hasVideo() || !v.videoWidth) { if (!opt.quiet) toast("Start the video first"); return; }
  const c = document.createElement("canvas"); c.width = v.videoWidth; c.height = v.videoHeight;
  c.getContext("2d").drawImage(v, 0, 0);
  const fmt = S.imageFormat === "png" ? "image/png" : "image/jpeg";
  const blob = await new Promise(r => c.toBlob(r, fmt, S.jpegQuality));
  const tag = opt.tag || $("capTag").value;
  const im = { id: uid("I"), procId: CUR.id, blob, tag, ts: Date.now(), inReport: !opt.ai && IMGS.filter(i => i.inReport).length < S.reportImages, w: c.width, h: c.height };
  if (opt.ai) { im.ai = true; im.aiConf = Math.round(opt.conf * 100) / 100; }
  await DB.put("images", im); IMGS.push(im); URLS.set(im.id, URL.createObjectURL(blob));
  const fl = $("flash"); fl.classList.add("on"); setTimeout(() => fl.classList.remove("on"), 60);
  if (!opt.ai && $("autoAdvance").checked) { const s = $("capTag"); if (s.selectedIndex < s.options.length - 2) s.selectedIndex++; }
  deriveFromImages(); renderGallery("capGallery", false);
}
function deriveFromImages() {
  if (!CUR) return;
  const tags = new Set(IMGS.map(i => i.tag));
  if (CUR.type === "colon" && CECAL_LANDMARKS.some(t => tags.has(t))) {
    const both = tags.has("Appendiceal orifice") && (tags.has("Ileocaecal valve") || tags.has("Terminal ileum"));
    if (both) CUR.f.cecum_photo = "yes";
  }
  if (CUR.type === "egd") CUR.f.landmarks_n = EGD_PHOTO_SET.filter(t => tags.has(t)).length;
  saveCur();
}
function pickMime() { for (const m of ["video/webm;codecs=vp9", "video/webm;codecs=vp8", "video/webm", "video/mp4"]) if (window.MediaRecorder && MediaRecorder.isTypeSupported(m)) return m; return ""; }
function toggleRecord() {
  if (CAP.rec) { CAP.rec.stop(); return; }
  if (!CUR) { toast("Create or open a procedure first"); return; }
  if (!hasVideo()) { toast("Start the video first"); return; }
  const stream = CAP.stream || ($("video").captureStream ? $("video").captureStream() : null);
  if (!stream) { toast("This browser cannot record a played file"); return; }
  const st = CAP.stream ? stream.getVideoTracks()[0].getSettings() : { width: $("video").videoWidth, height: $("video").videoHeight }, px = (st.width || 1920) * (st.height || 1080);
  const bps = px >= 3840 * 2160 ? 40e6 : px >= 1920 * 1080 ? 12e6 : 6e6;
  const mime = pickMime();
  try { CAP.rec = new MediaRecorder(stream, { mimeType: mime || undefined, videoBitsPerSecond: bps }); } catch (e) { alert("Recording not supported: " + e.message); return; }
  CAP.chunks = []; CAP.recStart = Date.now(); const proc = CUR;
  CAP.rec.ondataavailable = e => { if (e.data.size) CAP.chunks.push(e.data); };
  CAP.rec.onstop = async () => {
    const blob = new Blob(CAP.chunks, { type: CAP.rec.mimeType || "video/webm" }); CAP.rec = null;
    $("btnRecord").classList.remove("on"); $("recDot").classList.remove("on");
    const ext = (blob.type.includes("mp4") ? "mp4" : "webm");
    const name = `${proc.uhid}_${proc.date}_${PROC_TYPES[proc.type].short}_${new Date().toTimeString().slice(0, 8).replace(/:/g, "")}.${ext}`.replace(/[^\w.\-]/g, "_");
    let where = "Downloads";
    if (CAP.dir) { try { const fh = await CAP.dir.getFileHandle(name, { create: true }); const w = await fh.createWritable(); await w.write(blob); await w.close(); where = CAP.dir.name; } catch (e) { download(name, blob); } }
    else download(name, blob);
    proc.videos.push({ name, size: blob.size, ts: Date.now(), secs: Math.round((Date.now() - CAP.recStart) / 1000), where });
    await DB.put("procedures", proc); toast(`Video saved: ${name} (${(blob.size / 1e6).toFixed(1)} MB) → ${where}`); renderCapture();
  };
  CAP.rec.start(1000); $("btnRecord").classList.add("on"); $("recDot").classList.add("on");
}
const TIMERS = {
  colon: [["start", "Insertion start"], ["cecum", "Caecum reached"], ["end", "Scope out"]],
  egd: [["start", "Start"], ["end", "End"]],
  ercp: [["start", "Start"], ["papilla", "Papilla reached"], ["cannulated", "Deep cannulation"], ["end", "End"]],
  eus: [["start", "Start"], ["end", "End"]]
};
function pressTimer(k) {
  if (!CUR) return;
  if (CUR.timers[k] && !confirm("Reset this time to now?")) return;
  CUR.timers[k] = Date.now(); applyTimers(); saveCur(); renderTimers();
}
function applyTimers() {
  const t = CUR.timers, min = (a, b) => Math.round((t[b] - t[a]) / 6000) / 10;
  if (CUR.type === "colon" && t.cecum && t.end && t.end > t.cecum) CUR.f.withdrawal_min = min("cecum", "end");
  if (CUR.type === "egd" && t.start && t.end && t.end > t.start) CUR.f.inspection_min = min("start", "end");
  if (CUR.type === "ercp" && t.papilla && t.cannulated && t.cannulated > t.papilla) CUR.f.cannulation_min = min("papilla", "cannulated");
}
function renderTimers() {
  if (!CUR) { $("timerBtns").innerHTML = ""; $("timerInfo").textContent = ""; return; }
  $("timerBtns").innerHTML = TIMERS[CUR.type].map(([k, l]) => `<button class="btn sec ${CUR.timers[k] ? "done" : ""}" data-timer="${k}">${esc(l)}${CUR.timers[k] ? " " + new Date(CUR.timers[k]).toTimeString().slice(0, 8) : ""}</button>`).join("");
  const f = CUR.f, bits = [];
  if (CUR.type === "colon" && f.withdrawal_min) bits.push(`Withdrawal time: <b>${f.withdrawal_min} min</b>`);
  if (CUR.type === "egd" && f.inspection_min) bits.push(`Inspection time: <b>${f.inspection_min} min</b>`);
  if (CUR.type === "ercp" && f.cannulation_min) bits.push(`Time to deep cannulation: <b>${f.cannulation_min} min</b>`);
  $("timerInfo").innerHTML = bits.join(" · ");
}
function tickOverlay() {
  if (CAP.rec) { const s = Math.floor((Date.now() - CAP.recStart) / 1000); $("recTime").textContent = String(Math.floor(s / 60)).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0"); }
  if (CUR && $("capture").classList.contains("active")) {
    const t = CUR.timers; let line = `${CUR.uhid} ${CUR.name || ""} · ${PROC_TYPES[CUR.type].short} · ${CUR.endoscopist}`;
    const run = (a, l) => { if (t[a] && !t.end) { const s = Math.floor((Date.now() - t[a]) / 1000); line += `\n${l} ${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`; } };
    if (CUR.type === "colon") { if (t.cecum) run("cecum", "Withdrawal"); else run("start", "Insertion"); } else run("start", "Procedure");
    $("overlay").textContent = line;
  } else $("overlay").textContent = "";
}
function renderCapture() {
  $("kCap").textContent = S.captureKey; $("kRec").textContent = S.recordKey;
  if (!CUR) { $("capProc").innerHTML = `No procedure selected. <a href="#" id="lnkNew">Create one</a> or open one from the Worklist.`; $("lnkNew").onclick = e => { e.preventDefault(); newProcDialog(); }; $("capTag").innerHTML = ""; renderTimers(); $("capGallery").innerHTML = ""; $("nImgs").textContent = 0; return; }
  $("capProc").innerHTML = `<span class="tag" style="${tagStyle(CUR.type)}">${PROC_TYPES[CUR.type].short}</span> <b>${esc(CUR.uhid)}</b> ${esc(CUR.name || "")} · ${esc(CUR.age)} ${esc(CUR.sex)}<br><span class="help">${esc(CUR.endoscopist)} · ${esc(CUR.site)} · ${esc(CUR.date)}${CUR.videos.length ? ` · ${CUR.videos.length} video(s)` : ""}</span>`;
  const cur = $("capTag").value;
  $("capTag").innerHTML = LANDMARKS[CUR.type].map(t => `<option>${esc(t)}</option>`).join("");
  if (LANDMARKS[CUR.type].includes(cur)) $("capTag").value = cur;
  renderTimers(); renderGallery("capGallery", false);
}
function renderGallery(el, big) {
  $("nImgs").textContent = IMGS.length;
  const tags = CUR ? LANDMARKS[CUR.type] : [];
  $(el).innerHTML = IMGS.map((im, i) => `<div class="thumb ${im.inReport ? "sel" : ""}"><img src="${URLS.get(im.id)}" data-zoom="${im.id}" alt="">
    <select data-imtag="${im.id}">${tags.concat(tags.includes(im.tag) ? [] : [im.tag]).map(t => `<option ${t === im.tag ? "selected" : ""}>${esc(t)}</option>`).join("")}</select>
    <div class="row"><label class="chk"><input type="checkbox" data-imrep="${im.id}" ${im.inReport ? "checked" : ""}>report</label><span class="help">#${i + 1}${im.ai ? ` · AI ${Math.round((im.aiConf || 0) * 100)}%` : ""}</span><button class="btn sm danger" data-imdel="${im.id}">✕</button></div></div>`).join("") || `<p class="help">No images yet.</p>`;
}
async function galleryEvent(e) {
  const t = e.target;
  if (t.dataset.zoom) { $("dlgImgEl").src = URLS.get(t.dataset.zoom); $("dlgImg").showModal(); return; }
  const id = t.dataset.imtag || t.dataset.imrep || t.dataset.imdel; if (!id) return;
  const im = IMGS.find(i => i.id === id); if (!im) return;
  if (t.dataset.imtag && e.type === "change") { im.tag = t.value; await DB.put("images", im); deriveFromImages(); }
  if (t.dataset.imrep && e.type === "change") { im.inReport = t.checked; await DB.put("images", im); t.closest(".thumb").classList.toggle("sel", t.checked); }
  if (t.dataset.imdel && e.type === "click" && confirm("Delete this image?")) { await DB.del("images", id); IMGS = IMGS.filter(i => i.id !== id); URL.revokeObjectURL(URLS.get(id)); URLS.delete(id); deriveFromImages(); renderGallery("capGallery", false); if ($("report").classList.contains("active")) renderGallery("repGallery", true); }
}

/* ============================ report form ============================ */
const PATIENT_FIELDS = [
  { k: "uhid", l: "UHID / hospital no.", t: "text", req: 1, top: 1 }, { k: "name", l: "Patient name", t: "text", top: 1 },
  { k: "age", l: "Age", t: "num", req: 1, top: 1 }, { k: "sex", l: "Sex", t: "sel", o: [["", "—"], ["M", "Male"], ["F", "Female"]], top: 1 },
  { k: "phone", l: "Phone", t: "text", top: 1 }, { k: "referrer", l: "Referring doctor", t: "text", top: 1 },
  { k: "date", l: "Date", t: "date", req: 1, top: 1 }, { k: "time", l: "Time", t: "text", top: 1 },
  { k: "site", l: "Centre", t: "sel", top: 1, dyn: () => S.sites.map(s => [s, s]) }, { k: "endoscopist", l: "Endoscopist", t: "text", req: 1, top: 1, list: 1 },
  { k: "assistant", l: "Assistant / nurse", t: "text", top: 1 }
];
const getV = (p, fd) => fd.top ? p[fd.k] : p.f[fd.k];
function fieldHTML(p, fd) {
  const v = getV(p, fd); const val = v == null ? "" : v;
  const attr = `data-k="${fd.k}" ${fd.top ? 'data-top="1"' : ""}`;
  let inp;
  if (fd.t === "sel") { const o = fd.dyn ? fd.dyn() : fd.o; inp = `<select ${attr}>${o.map(([a, b]) => `<option value="${esc(a)}" ${String(a) === String(val) ? "selected" : ""}>${esc(b)}</option>`).join("")}</select>`; }
  else if (fd.t === "ta") inp = `<textarea ${attr}>${esc(val)}</textarea>`;
  else inp = `<input ${attr} type="${fd.t === "num" ? "number" : fd.t === "date" ? "date" : "text"}" ${fd.t === "num" ? 'step="any"' : ""} ${fd.min != null ? `min="${fd.min}"` : ""} ${fd.max != null ? `max="${fd.max}"` : ""} ${fd.list ? 'list="endoList"' : ""} value="${esc(val)}">`;
  return `<label class="${fd.req ? "req" : ""} ${fd.auto ? "auto" : ""} ${fd.t === "ta" ? "wide" : ""}" data-field="${fd.k}"><span>${esc(fd.l)}${fd.auto ? " (auto)" : ""}</span>${inp}</label>`;
}
function renderReport() {
  if (!CUR) { $("repEmpty").style.display = "block"; $("repBody").style.display = "none"; return; }
  $("repEmpty").style.display = "none"; $("repBody").style.display = "block";
  const p = CUR;
  $("repTitle").innerHTML = `<span class="tag" style="${tagStyle(p.type)}">${PROC_TYPES[p.type].short}</span> ${esc(PROC_TYPES[p.type].name)} — ${esc(p.uhid)} ${esc(p.name || "")}`;
  $("repStatus").className = "pill " + p.status; $("repStatus").textContent = p.status === "final" ? "Final" : "Draft";
  $("repPatient").innerHTML = PATIENT_FIELDS.map(fd => fieldHTML(p, fd)).join("");
  $("repCommon").innerHTML = COMMON_FIELDS.map(fd => fieldHTML(p, fd)).join("");
  $("repSpecTitle").textContent = PROC_TYPES[p.type].name + " details";
  $("repSpecific").innerHTML = PROC_FIELDS[p.type].map(fd => fieldHTML(p, fd)).join("");
  $("repOutcome").innerHTML = OUTCOME_FIELDS.map(fd => fieldHTML(p, fd)).join("");
  applyShow(); renderGallery("repGallery", true); renderAEs(); renderRepFu(); $("repMissing").style.display = "none";
}
function applyShow() {
  for (const fd of PROC_FIELDS[CUR.type]) { const el = document.querySelector(`#repSpecific [data-field="${fd.k}"]`); if (el) el.style.display = !fd.show || fd.show(CUR) ? "" : "none"; }
}
function onReportInput(e) {
  const el = e.target, k = el.dataset.k; if (!k || !CUR) return;
  let v = el.value; if (el.type === "number") v = v === "" ? "" : +v;
  if (el.dataset.top) CUR[k] = v; else CUR.f[k] = v;
  if (CUR.status === "final") { CUR.status = "draft"; $("repStatus").className = "pill draft"; $("repStatus").textContent = "Draft (edited)"; }
  applyShow(); saveCur(); el.closest("label").classList.remove("missing");
}
function missingFields(p) {
  const all = PATIENT_FIELDS.concat(COMMON_FIELDS, PROC_FIELDS[p.type]);
  return all.filter(fd => fd.req && (!fd.show || fd.show(p)) && (getV(p, fd) === "" || getV(p, fd) == null));
}
async function finalise() {
  const miss = missingFields(CUR);
  document.querySelectorAll("#repBody label.missing").forEach(l => l.classList.remove("missing"));
  if (miss.length) {
    miss.forEach(fd => { const el = document.querySelector(`#repBody [data-field="${fd.k}"]`); if (el) el.classList.add("missing"); });
    $("repMissing").style.display = "block"; $("repMissing").innerHTML = `<b>Quality fields missing:</b> ${miss.map(m => esc(m.l)).join(", ")}. These feed the quality indicators.`;
    if (!confirm(`${miss.length} required field(s) are empty. Finalise anyway?`)) return;
  }
  if (CUR.type === "colon" && +CUR.f.polyps_removed > 0 && CUR.f.adenomas === "" && !CUR.f.histology_pending) CUR.f.histology_pending = "yes";
  CUR.status = "final"; CUR.finalised = Date.now(); await saveCur(true); renderReport(); toast("Report finalised");
}

/* ============================ adverse events ============================ */
function aeFormHTML() {
  const sel = (n, o) => `<select name="${n}">${o.map(([a, b]) => `<option value="${esc(a)}">${esc(b)}</option>`).join("")}</select>`;
  return `<label>Event type${sel("type", AE_TYPES.map(t => [t, t]))}</label>
   <label>Timing${sel("timing", [["intra", "Intra-procedure"], ["24h", "≤24 hours"], ["30d", "1–30 days"]])}</label>
   <label>Date detected<input type="date" name="date" value="${today()}"></label>
   <label>ASGE severity${sel("asge", ASGE_SEV)}</label>
   <label class="wide">AGREE grade${sel("agree", AGREE)}</label>
   <label>Extra cost to patient (${esc(S.currency)})<input type="number" name="cost" min="0"></label>
   <label>Extra hospital days<input type="number" name="days" min="0"></label>
   <label>ICU days<input type="number" name="icu" min="0"></label>
   <label class="wide">Management / outcome<textarea name="notes"></textarea></label>
   <div><button class="btn" type="submit">Add adverse event</button></div>`;
}
function renderAEs() {
  const L = CUR.aes || [];
  $("aeList").innerHTML = L.length ? `<table><thead><tr><th>Type</th><th>Timing</th><th>Date</th><th>ASGE</th><th>AIG-AGREE</th><th>Cost</th><th>Days / ICU</th><th>Management</th><th></th></tr></thead><tbody>${L.map((a, i) => `<tr><td>${esc(a.type)}</td><td>${esc(a.timing)}</td><td>${esc(a.date)}</td><td>${esc(a.asge)}</td><td><b>${esc(a.agree)}${a.econ ? "-" + esc(a.econ) : ""}</b></td><td>${a.cost ? esc(S.currency) + (+a.cost).toLocaleString() : ""}</td><td>${esc(a.days || 0)} / ${esc(a.icu || 0)}</td><td>${esc(a.notes)}</td><td><button class="btn sm danger" data-aedel="${i}">✕</button></td></tr>`).join("")}</tbody></table>` : `<p class="help">No adverse events recorded.</p>`;
  $("aeForm").innerHTML = aeFormHTML();
}
async function addAE(e) {
  e.preventDefault();
  const a = Object.fromEntries(new FormData(e.target));
  a.cost = a.cost === "" ? "" : +a.cost; a.econ = aigSuffix(+a.cost, S.baselineCost); a.id = uid("A");
  CUR.aes.push(a); await saveCur(true); renderAEs(); $("aeAdd").open = false; toast(`Adverse event recorded: AGREE ${a.agree}${a.econ ? "-" + a.econ : ""}`);
}

/* ============================ follow-up ============================ */
function fuDue() {
  const t = today();
  const d24 = PROCS.filter(p => !p.fu24.status && p.date <= t && p.date >= addDays(t, -7));
  const d30 = PROCS.filter(p => !p.fu30.status && daysSince(p.date) >= 30 && daysSince(p.date) <= 90);
  const soon = PROCS.filter(p => !p.fu30.status && daysSince(p.date) >= 23 && daysSince(p.date) < 30);
  return { d24, d30, soon };
}
function fuRow(p, which) {
  return `<tr><td>${esc(p.date)}</td><td><span class="tag" style="${tagStyle(p.type)}">${PROC_TYPES[p.type].short}</span></td><td>${esc(p.uhid)} ${esc(p.name || "")}</td><td>${esc(p.phone || "")}</td><td>${esc(p.endoscopist)}</td><td>${esc(p.site)}</td>
  <td style="white-space:nowrap">${which ? `<button class="btn sm" data-fu="${which}|ok|${p.id}">No problems</button> <button class="btn sm sec" data-fu="${which}|ae|${p.id}">Adverse event…</button> <button class="btn sm sec" data-fu="${which}|unreachable|${p.id}">Unreachable</button>` : `<button class="btn sm sec" data-rep="${p.id}">Open</button>`}</td></tr>`;
}
const fuTable = (rows, which) => rows.length ? `<table><thead><tr><th>Date</th><th>Type</th><th>Patient</th><th>Phone</th><th>Endoscopist</th><th>Centre</th><th></th></tr></thead><tbody>${rows.map(p => fuRow(p, which)).join("")}</tbody></table>` : `<p class="help">Nothing due.</p>`;
function renderFollowup() { const d = fuDue(); $("fu24").innerHTML = fuTable(d.d24, "fu24"); $("fu30").innerHTML = fuTable(d.d30, "fu30"); $("fuSoon").innerHTML = fuTable(d.soon, ""); updateHeader(); }
async function doFollowup(which, status, id) {
  const p = PROCS.find(x => x.id === id); if (!p) return;
  const notes = status === "unreachable" ? "" : (prompt("Notes (optional):") || "");
  p[which] = { status, date: today(), notes };
  if (which === "fu30" && status === "ok" && (p.type === "ercp" || p.type === "eus")) { p.f.fu_hospital_visit = p.f.fu_hospital_visit || "no"; if (p.type === "ercp") p.f.fu_biliary_intervention = p.f.fu_biliary_intervention || "no"; }
  await DB.put("procedures", p);
  if (status === "ae") { await openProc(p.id, "report"); $("aeAdd").open = true; $("aeAdd").scrollIntoView({ behavior: "smooth" }); toast("Record the adverse event below"); return; }
  renderFollowup();
}
function renderRepFu() {
  const p = CUR, s = x => x.status ? `<b>${esc(x.status)}</b> on ${esc(x.date)}${x.notes ? " – " + esc(x.notes) : ""}` : "not yet done";
  $("repFu").innerHTML = `<p>24-hour review: ${s(p.fu24)}<br>30-day call (due ${esc(addDays(p.date, 30))}): ${s(p.fu30)}</p>
   <div class="row"><button class="btn sm sec" data-fu="fu24|ok|${p.id}">24-h: no problems</button><button class="btn sm sec" data-fu="fu30|ok|${p.id}">30-day: no problems</button><button class="btn sm sec" data-fu="fu30|unreachable|${p.id}">30-day: unreachable</button></div>
   ${aiSummary(p) ? `<p class="help" style="margin-top:8px">${esc(aiSummary(p))}</p>` : ""}
   ${p.videos.length ? `<p class="help" style="margin-top:8px">Videos: ${p.videos.map(v => esc(v.name) + ` (${v.secs}s, ${(v.size / 1e6).toFixed(1)} MB, ${esc(v.where)})`).join("; ")}</p>` : ""}`;
}

/* ============================ quality engine ============================ */
function computeQI(type, rows, allRowsForVolume) {
  const out = {};
  for (const q of QI[type]) {
    if (q.kind === "count") { out[q.k] = { x: allRowsForVolume.length, n: allRowsForVolume.length, v: allRowsForVolume.length }; continue; }
    if (q.kind === "mean") { const vals = rows.filter(p => q.den(p, S)).map(q.val); const n = vals.length, m = n ? vals.reduce((a, b) => a + b, 0) / n : null; const sd = n > 1 ? Math.sqrt(vals.reduce((a, b) => a + (b - m) ** 2, 0) / (n - 1)) : 0; out[q.k] = { n, v: m, ci: n ? [Math.max(0, m - 1.96 * sd / Math.sqrt(n)), m + 1.96 * sd / Math.sqrt(n)] : [null, null] }; continue; }
    let x = 0, n = 0;
    if (q.kind === "ratio") { for (const p of rows) { n += q.sumDen(p); x += q.sumNum(p); } }
    else { for (const p of rows) if (q.den(p, S)) { n++; if (q.num(p, S)) x++; } }
    const ci = wilson(x, n), mul = q.kind === "per1000" ? 1000 : 1;
    out[q.k] = { x, n, v: n ? x / n * mul : null, ci: ci.map(c => c == null ? null : c * mul) };
  }
  return out;
}
const scale = (q, v) => q.kind === "prop" || q.kind === "ratio" ? v * 100 : v;
function qStatus(type, q, r) {
  const t = tgt(type, q);
  if (q.kind === "count") return t && t[0] != null ? (r.v >= t[0] ? "green" : "amber") : "info";
  if (r.v == null) return "low";
  const minN = ["adr", "apc", "ssldr"].includes(q.k) ? S.adrMinN : S.minN;
  if (r.n < minN && q.kind !== "per1000" && !q.lower) return "low";
  if (!t || t[0] == null) return "info";
  const v = scale(q, r.v), mn = t[0], asp = t[1] == null ? mn : t[1];
  if (!q.lower) return v >= asp ? "green" : v >= mn ? "amber" : "red";
  if (v <= asp) return "green"; if (v <= mn) return "amber";
  return r.ci && r.ci[0] != null && scale(q, r.ci[0]) <= mn ? "watch" : "red";
}
function fmtQ(q, v) { if (v == null) return "–"; if (q.kind === "count") return String(v); if (q.kind === "mean") return q.k === "apc" ? v.toFixed(2) : v.toFixed(1); if (q.kind === "per1000") return v.toFixed(1) + "/1000"; return (v * 100).toFixed(1) + "%"; }
function tText(type, q) { const t = tgt(type, q); if (!t || t[0] == null) return "track"; const u = q.kind === "prop" || q.kind === "ratio" ? "%" : q.kind === "per1000" ? "/1000" : ""; const s = q.lower ? "≤" : "≥"; return t[1] != null && t[1] !== t[0] ? `${s}${t[0]}${u} (aspire ${t[1]}${u})` : `${s}${t[0]}${u}`; }
const STL = { green: "Target met", amber: "Minimum met", watch: "Above target, not significant", red: "Below standard", low: "Too few cases", info: "No target" };

function qFilter() {
  const type = $("qType").value, from = $("qFrom").value, to = $("qTo").value, site = $("qSite").value, endo = $("qEndo").value;
  const base = PROCS.filter(p => p.type === type && (!site || p.site === site));
  const inPeriod = base.filter(p => (!from || p.date >= from) && (!to || p.date <= to));
  const volFrom = addMonths(to || today(), -12);
  return { type, to, site, endo, base, inPeriod, vol: p => p.date > volFrom && p.date <= (to || today()) };
}
function renderQuality() {
  const { type, endo, base, inPeriod, vol } = qFilter();
  $("qTitle").textContent = `${PROC_TYPES[type].name}: ${inPeriod.length} procedures in period`;
  const names = [...new Set(inPeriod.map(p => p.endoscopist))].sort();
  const groups = (endo ? [endo] : names).map(n => [n, inPeriod.filter(p => p.endoscopist === n), base.filter(p => p.endoscopist === n && vol(p))]);
  const sites = [...new Set(inPeriod.map(p => p.site))].sort();
  if (!endo && sites.length > 1) for (const s of sites) groups.push(["Centre: " + s, inPeriod.filter(p => p.site === s), base.filter(p => p.site === s && vol(p))]);
  if (endo && sites.length > 1) for (const s of sites) groups.push([endo + " @ " + s, inPeriod.filter(p => p.site === s && p.endoscopist === endo), base.filter(p => p.site === s && p.endoscopist === endo && vol(p))]);
  if (!endo) groups.push(["All endoscopists", inPeriod, base.filter(vol)]);
  const qs = QI[type];
  $("qTable").innerHTML = inPeriod.length ? `<table><thead><tr><th>Indicator</th><th>Target</th><th>Source</th>${groups.map(g => `<th class="n">${esc(g[0])}</th>`).join("")}</tr></thead><tbody>${qs.map(q => `<tr><td>${esc(q.l)}</td><td>${esc(tText(type, q))}</td><td class="help">${esc(q.src)}</td>${groups.map(([, rows, vrows]) => { const r = computeQI(type, rows, vrows)[q.k], st = qStatus(type, q, r); return `<td class="n c-${st}" title="${STL[st]}">${fmtQ(q, r.v)}${q.kind !== "count" ? `<br><span class="help">n=${r.n}${r.ci && r.ci[0] != null ? ` · ${fmtQ(q, r.ci[0])}–${fmtQ(q, r.ci[1])}` : ""}</span>` : `<br><span class="help">last 12 mo</span>`}</td>`; }).join("")}</tr>`).join("")}</tbody></table>` : `<p class="help">No ${esc(PROC_TYPES[type].name)} procedures in this period.</p>`;
  // charts
  const isColon = type === "colon";
  $("qFunnel").parentElement.style.display = isColon ? "" : "none"; $("qCharts").style.gridTemplateColumns = isColon ? "" : "1fr";
  if (isColon) $("qFunnel").innerHTML = funnelSVG(inPeriod);
  const vm = $("vladMetric"); const prevV = vm.value;
  vm.innerHTML = qs.filter(q => q.kind === "prop" && !q.lower && tgt(type, q) && tgt(type, q)[0] != null).map(q => `<option value="${q.k}">${esc(q.l)}</option>`).join("");
  if ([...vm.options].some(o => o.value === prevV)) vm.value = prevV;
  $("qVlad").innerHTML = vladSVG(type, endo ? inPeriod.filter(p => p.endoscopist === endo) : inPeriod, vm.value);
  $("qAICard").style.display = isColon ? "" : "none";
  if (isColon) $("qAI").innerHTML = aiCompareHTML(groups.filter(g => !/^Centre: |@/.test(g[0])));
  // AE matrix
  const aes = inPeriod.flatMap(p => (p.aes || []).map(a => a));
  const grades = AGREE.map(g => g[0]), econ = ["", "α", "β", "γ", "δ", "ε"];
  $("qAE").innerHTML = aes.length ? `<table><thead><tr><th>AGREE grade</th>${econ.map(e => `<th class="n">${e || "no cost"}</th>`).join("")}<th class="n">Total</th><th class="n">Rate</th></tr></thead><tbody>${grades.map(g => { const r = aes.filter(a => a.agree === g); return r.length ? `<tr><td>${g}</td>${econ.map(e => `<td class="n">${r.filter(a => (a.econ || "") === e).length || ""}</td>`).join("")}<td class="n"><b>${r.length}</b></td><td class="n">${(r.length / inPeriod.length * 100).toFixed(2)}%</td></tr>` : ""; }).join("")}</tbody></table>
    <p class="help">By type: ${[...new Set(aes.map(a => a.type))].map(t => `${esc(t)} ${aes.filter(a => a.type === t).length}`).join(" · ")}. Economic suffix: α ≈1×, β 2–5×, γ 6–20×, δ 21–50×, ε >50× the baseline (${esc(S.currency)}${S.baselineCost}).</p>` : `<p class="help">No adverse events recorded in this period.</p>`;
}
// ADR with vs without AI (CADe), per endoscopist. Observational: case mix and AI use are not randomised.
function aiCompareHTML(groups) {
  const q = QI.colon.find(x => x.k === "adr"), pct = v => v == null ? "–" : (v * 100).toFixed(1) + "%";
  const cell = rows => { const el = rows.filter(p => q.den(p, S)), x = el.filter(p => q.num(p, S)).length, n = el.length, ci = wilson(x, n);
    return { n, v: n ? x / n : null, html: n ? `${pct(x / n)}<br><span class="help">${x}/${n} · ${pct(ci[0])}–${pct(ci[1])}</span>` : "–" }; };
  const body = groups.map(([name, rows]) => {
    const yes = cell(rows.filter(p => p.f.cade === "yes")), no = cell(rows.filter(p => p.f.cade !== "yes"));
    const logged = rows.filter(p => p.ai && p.ai.activeSecs > 0), alerts = logged.length ? logged.reduce((a, p) => a + (p.ai.alerts || 0), 0) / logged.length : null;
    const diff = yes.v != null && no.v != null ? (yes.v - no.v) * 100 : null;
    return `<tr><td>${esc(name)}</td><td class="n">${yes.html}</td><td class="n">${no.html}</td><td class="n">${diff == null ? "–" : (diff > 0 ? "+" : "") + diff.toFixed(1) + " points"}</td><td class="n">${rows.length ? (rows.filter(p => p.f.cade === "yes").length / rows.length * 100).toFixed(0) + "%" : "–"}</td><td class="n">${alerts == null ? "–" : alerts.toFixed(1)}</td></tr>`;
  }).join("");
  return body ? `<div class="scroll"><table><thead><tr><th>Endoscopist</th><th class="n">ADR with AI</th><th class="n">ADR without AI</th><th class="n">Difference</th><th class="n">AI used (% of colonoscopies)</th><th class="n">AI alerts per case (logged)</th></tr></thead><tbody>${body}</tbody></table></div>
  <p class="help">ADR uses the same eligible colonoscopies as the main table; "with AI" = the <i>AI / CADe used</i> field is Yes (set automatically after 30 s of AI use). This is an observational comparison, not a trial: case mix may differ, so judge differences with the confidence intervals and at least 100 cases in each column. Randomised trials of CADe mostly report absolute ADR gains of about 5–10 points; some real-world studies found little or no gain.</p>` : `<p class="help">No colonoscopies in this period.</p>`;
}
function funnelSVG(rows) {
  const q = QI.colon.find(x => x.k === "adr"); const names = [...new Set(rows.map(p => p.endoscopist))];
  const pts = names.map(n => { const r = computeQI("colon", rows.filter(p => p.endoscopist === n), [])[q.k]; return { n, N: r.n, v: r.v }; }).filter(p => p.N > 0);
  const unit = computeQI("colon", rows, [])[q.k]; if (!pts.length || unit.v == null) return `<p class="help">No ADR-eligible procedures.</p>`;
  const p0 = unit.v, W = 520, H = 300, L = 44, R = 12, T = 12, B = 36, maxN = Math.max(...pts.map(p => p.N), 40) * 1.1;
  const lim = (n, z) => { const se = Math.sqrt(Math.max(p0 * (1 - p0), 1e-6) / n); return [p0 - z * se, p0 + z * se]; };
  const vals = pts.map(p => p.v).concat(p0, lim(maxN / 5, 3.09)); const ymin = Math.max(0, Math.min(...vals) - .05), ymax = Math.min(1, Math.max(...vals) + .05);
  const X = n => L + n / maxN * (W - L - R), Y = v => T + (1 - (v - ymin) / (ymax - ymin)) * (H - T - B);
  let g = ""; for (let i = 0; i <= 5; i++) { const v = ymin + (ymax - ymin) * i / 5; g += `<line x1="${L}" x2="${W - R}" y1="${Y(v)}" y2="${Y(v)}" stroke="#eef0f3"/><text x="${L - 5}" y="${Y(v) + 4}" text-anchor="end">${(v * 100).toFixed(0)}%</text>`; const n = maxN * i / 5; g += `<text x="${X(n)}" y="${H - B + 15}" text-anchor="middle">${Math.round(n)}</text>`; }
  for (const [z, c] of [[1.96, "#a76400"], [3.09, "#b42318"]]) for (const s of [0, 1]) { let d = ""; for (let k = 1; k <= 60; k++) { const n = Math.max(4, maxN * k / 60), v = Math.min(ymax, Math.max(ymin, lim(n, z)[s])); d += (d ? "L" : "M") + X(n).toFixed(1) + "," + Y(v).toFixed(1); } g += `<path d="${d}" fill="none" stroke="${c}" stroke-dasharray="4,4"/>`; }
  g += `<line x1="${L}" x2="${W - R}" y1="${Y(p0)}" y2="${Y(p0)}" stroke="#0f5c8c" stroke-width="2"/>`;
  const t = tgt("colon", q); if (t && t[0] != null) g += `<line x1="${L}" x2="${W - R}" y1="${Y(t[0] / 100)}" y2="${Y(t[0] / 100)}" stroke="#1e8a4c" stroke-dasharray="7,4"/><text x="${W - R}" y="${Y(t[0] / 100) - 4}" text-anchor="end" fill="#1e8a4c">target</text>`;
  for (const p of pts) { const [lo, hi] = lim(p.N, 3.09); const c = p.v < lo ? "#b42318" : p.v > hi ? "#1e8a4c" : "#0f5c8c"; g += `<circle cx="${X(p.N)}" cy="${Y(p.v)}" r="6" fill="${c}"><title>${esc(p.n)} ${(p.v * 100).toFixed(1)}% n=${p.N}</title></circle><text x="${X(p.N) + 8}" y="${Y(p.v) + 4}">${esc(p.n)}</text>`; }
  g += `<text x="${(L + W) / 2}" y="${H - 4}" text-anchor="middle">ADR-eligible procedures (centre = unit ADR; dashed = 95% / 99.8% limits)</text>`;
  return `<svg viewBox="0 0 ${W} ${H}" width="100%">${g}</svg>`;
}
function vladSVG(type, rows, key) {
  const q = QI[type].find(x => x.k === key); if (!q) return `<p class="help">No indicator.</p>`;
  const t = tgt(type, q); if (!t || t[0] == null) return `<p class="help">This indicator has no target.</p>`;
  const p0 = t[0] / 100; const cases = rows.slice().sort((a, b) => a.date.localeCompare(b.date)).filter(p => q.den(p, S));
  if (cases.length < 2) return `<p class="help">Not enough eligible cases.</p>`;
  let y = 0; const pts = [[0, 0]]; cases.forEach((p, i) => { y += (q.num(p, S) ? 1 : 0) - p0; pts.push([i + 1, y]); });
  const W = 520, H = 260, L = 40, R = 12, T = 12, B = 30, ys = pts.map(p => p[1]), ymin = Math.min(0, ...ys) - 1, ymax = Math.max(0, ...ys) + 1;
  const X = i => L + i / cases.length * (W - L - R), Y = v => T + (1 - (v - ymin) / (ymax - ymin)) * (H - T - B);
  let g = `<line x1="${L}" x2="${W - R}" y1="${Y(0)}" y2="${Y(0)}" stroke="#9aa4b1"/>`;
  for (let i = 0; i <= 4; i++) { const v = ymin + (ymax - ymin) * i / 4; g += `<text x="${L - 5}" y="${Y(v) + 4}" text-anchor="end">${(Math.round(v) || 0)}</text>`; }
  g += `<path d="${pts.map((p, i) => (i ? "L" : "M") + X(p[0]).toFixed(1) + "," + Y(p[1]).toFixed(1)).join("")}" fill="none" stroke="${y >= 0 ? "#1e8a4c" : "#b42318"}" stroke-width="2"/>`;
  g += `<text x="${(L + W) / 2}" y="${H - 6}" text-anchor="middle">Case number (${cases.length} eligible) · target ${t[0]}% · final ${y >= 0 ? "+" : ""}${y.toFixed(1)}</text>`;
  return `<svg viewBox="0 0 ${W} ${H}" width="100%">${g}</svg>`;
}

/* ============================ exports ============================ */
function exportType() {
  const { type, inPeriod } = qFilter();
  const keys = PROC_FIELDS[type].map(f => f.k).concat(COMMON_FIELDS.map(f => f.k), ["comfort", "satisfaction"]);
  const rows = inPeriod.map(p => { const r = { id: p.id, date: p.date, site: p.site, endoscopist: p.endoscopist, uhid: p.uhid, age: p.age, sex: p.sex, status: p.status }; keys.forEach(k => r[k] = p.f[k]); r.adverse_events = (p.aes || []).map(a => `${a.type} ${a.agree}${a.econ ? "-" + a.econ : ""}`).join("; "); r.fu24 = p.fu24.status || ""; r.fu30 = p.fu30.status || ""; const a = p.ai || {}; r.ai_minutes = a.activeSecs ? Math.round(a.activeSecs / 6) / 10 : ""; r.ai_alerts = a.activeSecs ? a.alerts : ""; r.ai_alerts_withdrawal = a.activeSecs ? a.alertsWithdrawal : ""; r.ai_model = a.model || ""; return r; });
  download(`endoqi_${type}_${today()}.csv`, csv(rows, ["id", "date", "site", "endoscopist", "uhid", "age", "sex", "status"].concat(keys, ["adverse_events", "fu24", "fu30", "ai_minutes", "ai_alerts", "ai_alerts_withdrawal", "ai_model"])));
}
function exportQA() {
  const rows = PROCS.filter(p => p.type === "colon").map(p => ({
    id: p.id, date: p.date, endoscopist: p.endoscopist, patient_id: p.uhid, age: p.age, sex: p.sex, indication: p.f.indication, cade: p.f.cade, cecum_reached: p.f.cecum_reached, cecum_photo: p.f.cecum_photo,
    bbps_right: p.f.bbps_right, bbps_transverse: p.f.bbps_transverse, bbps_left: p.f.bbps_left, bbps_total: "", withdrawal_min: p.f.withdrawal_min, polyps_detected: p.f.polyps_detected, polyps_removed: p.f.polyps_removed,
    polyps_retrieved: p.f.polyps_retrieved, histology_pending: p.f.histology_pending, adenomas: p.f.adenomas, ssl: p.f.ssl, advanced_adenoma: p.f.advanced_adenoma, cancer: p.f.cancer,
    perforation: hasAE(p, /Perforation/) ? "yes" : (p.fu30.status ? "no" : ""), bleeding: hasAE(p, /Bleeding/, "II") ? "yes" : (+p.f.polyps_removed > 0 && p.fu30.status ? "no" : ""), discomfort: p.f.comfort, notes: p.site
  }));
  download(`colonoscopy_for_qa_toolkit_${today()}.csv`, csv(rows, ["id", "date", "endoscopist", "patient_id", "age", "sex", "indication", "cade", "cecum_reached", "cecum_photo", "bbps_right", "bbps_transverse", "bbps_left", "bbps_total", "withdrawal_min", "polyps_detected", "polyps_removed", "polyps_retrieved", "histology_pending", "adenomas", "ssl", "advanced_adenoma", "cancer", "perforation", "bleeding", "discomfort", "notes"]));
}
function exportAE() {
  const rows = PROCS.flatMap(p => (p.aes || []).map(a => ({ procedure_id: p.id, proc_date: p.date, type: PROC_TYPES[p.type].short, site: p.site, endoscopist: p.endoscopist, uhid: p.uhid, age: p.age, asa: p.f.asa, sedation: p.f.sedation, antithrombotics: p.f.anticoag, event: a.type, timing: a.timing, detected: a.date, asge: a.asge, agree: a.agree, aig_economic: a.econ, aig_agree: a.agree + (a.econ ? "-" + a.econ : ""), cost: a.cost, hospital_days: a.days, icu_days: a.icu, management: a.notes })));
  download(`adverse_event_register_${today()}.csv`, csv(rows, Object.keys(rows[0] || { procedure_id: 1 })));
}

/* ============================ printed report ============================ */
function aiSummary(p) {
  const a = p.ai; if (!a || !a.used || !(a.activeSecs > 0)) return "";
  return `AI-assisted polyp detection (CADe) was used for ${Math.round(a.activeSecs / 60 * 10) / 10} min: ${a.alerts} AI alert${a.alerts === 1 ? "" : "s"}${p.type === "colon" ? ` (${a.alertsWithdrawal} during withdrawal)` : ""}. Model: ${a.model || "unknown"}.`;
}
function summaryLines(p) {
  const out = [];
  for (const fd of COMMON_FIELDS.concat(PROC_FIELDS[p.type])) {
    if (fd.show && !fd.show(p)) continue;
    let v = p.f[fd.k]; if (v === "" || v == null) continue;
    if (fd.o) { const o = fd.o.find(x => String(x[0]) === String(v)); v = o ? o[1] : v; }
    if (/_min$/.test(fd.k) && !/min\)/.test(fd.l)) v += " min";
    out.push([fd.l, v]);
  }
  return out;
}
async function printReport(id) {
  if (id && (!CUR || CUR.id !== id)) await openProc(id);
  const p = CUR; if (!p) return;
  const imgs = IMGS.filter(i => i.inReport).slice(0, S.reportImages);
  const cols = imgs.length <= 4 ? "c2" : imgs.length > 9 ? "c4" : "";
  const kv = arr => `<div class="kv">${arr.map(([k, v]) => `<div><span>${esc(k)}:</span> <b>${esc(v)}</b></div>`).join("")}</div>`;
  const toData = b => new Promise(r => { const fr = new FileReader(); fr.onload = () => r(fr.result); fr.readAsDataURL(b); });
  const srcs = await Promise.all(imgs.map(i => toData(i.blob)));
  const intra = (p.aes || []).filter(a => a.timing === "intra");
  $("printArea").innerHTML = `<div class="rp">
   <div class="rp-head">${S.logo ? `<img src="${S.logo}" alt="">` : ""}<div><div class="h1">${esc(S.hospital || "Endoscopy Unit")}</div><div>${esc(S.address)} ${S.phone ? "· " + esc(S.phone) : ""}</div><div><b>${esc(PROC_TYPES[p.type].name)} report</b> · ${esc(p.site)}</div></div></div>
   ${kv([["Patient", p.name || "—"], ["UHID", p.uhid], ["Age / Sex", `${p.age} / ${p.sex || "—"}`], ["Date", `${p.date} ${p.time || ""}`], ["Endoscopist", p.endoscopist], ["Assistant", p.assistant || "—"], ["Referred by", p.referrer || "—"]])}
   <h4>Procedure details</h4>${kv(summaryLines(p))}
   ${imgs.length ? `<h4>Images</h4><div class="imgs ${cols}">${imgs.map((im, i) => `<figure><img src="${srcs[i]}"><figcaption>${i + 1}. ${esc(im.tag)}</figcaption></figure>`).join("")}</div>` : ""}
   ${p.f.findings ? `<h4>Findings</h4><div>${esc(p.f.findings).replace(/\n/g, "<br>")}</div>` : ""}
   ${p.f.diagnosis ? `<h4>Diagnosis / impression</h4><div><b>${esc(p.f.diagnosis).replace(/\n/g, "<br>")}</b></div>` : ""}
   ${p.f.recommendations ? `<h4>Recommendations</h4><div>${esc(p.f.recommendations).replace(/\n/g, "<br>")}</div>` : ""}
   ${aiSummary(p) ? `<p style="font-size:10.5px;color:#333"><i>${esc(aiSummary(p))} AI is an aid only; all findings were assessed by the endoscopist.</i></p>` : ""}
   ${intra.length ? `<h4>Intra-procedural events</h4><div>${intra.map(a => esc(`${a.type} (AGREE ${a.agree}) – ${a.notes || ""}`)).join("<br>")}</div>` : ""}
   ${p.type === "colon" && +p.f.polyps_removed > 0 ? `<p><i>Histology awaited; final surveillance interval will be confirmed with pathology.</i></p>` : ""}
   <div class="sign"><div>${p.status === "final" ? "" : "<b>DRAFT – not finalised</b>"}</div><div>____________________<br>${esc(p.endoscopist)}</div></div>
   <div class="foot">Generated by EndoQI Capture on ${new Date().toLocaleString()} · Report ID ${esc(p.id)}</div></div>`;
  setTimeout(() => window.print(), 150);
}

/* ============================ settings ============================ */
function fillLists() {
  $("endoList").innerHTML = S.endoscopists.map(n => `<option value="${esc(n)}">`).join("");
  const ty = Object.entries(PROC_TYPES).map(([k, v]) => `<option value="${k}">${esc(v.name)}</option>`).join("");
  $("wlType").innerHTML = `<option value="">All</option>` + ty; $("qType").innerHTML = ty; $("sTgtType").innerHTML = ty;
  $("wlSite").innerHTML = `<option value="">All</option>` + S.sites.map(s => `<option>${esc(s)}</option>`).join("");
  $("qSite").innerHTML = `<option value="">All centres</option>` + S.sites.map(s => `<option>${esc(s)}</option>`).join("");
  const endos = [...new Set(PROCS.map(p => p.endoscopist).concat(S.endoscopists))].filter(Boolean).sort();
  const cur = $("qEndo").value; $("qEndo").innerHTML = `<option value="">All</option>` + endos.map(n => `<option ${n === cur ? "selected" : ""}>${esc(n)}</option>`).join("");
}
function renderSettings() {
  $("sHospital").value = S.hospital; $("sAddress").value = S.address; $("sPhone").value = S.phone; $("sSites").value = S.sites.join(", "); $("sEndos").value = S.endoscopists.join(", ");
  $("sRes").value = S.resolution; $("sFmt").value = S.imageFormat; $("sCapKey").value = S.captureKey; $("sRecKey").value = S.recordKey; $("sRepImgs").value = S.reportImages;
  $("sAdrAge").value = S.adrMinAge; $("sAdrScope").value = S.adrScope; $("sMinN").value = S.minN; $("sAdrMinN").value = S.adrMinN; $("sBase").value = S.baselineCost; $("sCur").value = S.currency;
  $("sAiConf").value = AI.cfg("aiConf"); $("sAiHits").value = String(AI.cfg("aiMinHits")); $("sAiFps").value = String(AI.cfg("aiMaxFps")); $("sAiBackend").value = AI.cfg("aiBackend");
  $("sAiImgsz").value = String(AI.cfg("aiImgsz")); $("sAiColor").value = AI.cfg("aiColor"); $("sAiKey").value = AI.cfg("aiKey");
  $("sAiBeep").checked = !!AI.cfg("aiBeep"); $("sAiSnap").checked = !!AI.cfg("aiSnapshot"); $("sAiShowConf").checked = !!AI.cfg("aiShowConf");
  AI.status();
  renderTargets();
}
function renderTargets() {
  const type = $("sTgtType").value || "colon";
  $("sTargets").innerHTML = `<table><thead><tr><th>Indicator</th><th>Direction</th><th>Minimum</th><th>Aspirational</th><th>Source of default</th></tr></thead><tbody>${QI[type].map(q => { const t = tgt(type, q); return `<tr><td>${esc(q.l)}</td><td>${q.kind === "count" ? "volume" : q.lower ? "lower is better" : "higher is better"}</td><td><input type="number" step="any" style="width:90px" data-tmin="${q.k}" value="${t && t[0] != null ? t[0] : ""}"></td><td><input type="number" step="any" style="width:90px" data-tasp="${q.k}" value="${t && t[1] != null ? t[1] : ""}"></td><td class="help">${esc(q.src)}</td></tr>`; }).join("")}</tbody></table><p class="help">For % indicators enter percentages (35 = 35%). Defaults marked "verify" should be checked against the full guideline text.</p>`;
}
function saveSettings() {
  S.hospital = $("sHospital").value.trim(); S.address = $("sAddress").value.trim(); S.phone = $("sPhone").value.trim();
  S.sites = $("sSites").value.split(",").map(s => s.trim()).filter(Boolean); if (!S.sites.length) S.sites = ["Centre 1"];
  S.endoscopists = $("sEndos").value.split(",").map(s => s.trim()).filter(Boolean);
  S.resolution = $("sRes").value; S.imageFormat = $("sFmt").value; S.reportImages = +$("sRepImgs").value;
  S.adrMinAge = +$("sAdrAge").value || 45; S.adrScope = $("sAdrScope").value; S.minN = +$("sMinN").value || 75; S.adrMinN = +$("sAdrMinN").value || 100;
  S.baselineCost = +$("sBase").value || 3000; S.currency = $("sCur").value || "₹";
  const oldBackend = AI.cfg("aiBackend"), oldSz = AI.cfg("aiImgsz");
  S.aiConf = Math.min(0.95, Math.max(0.05, +$("sAiConf").value || 0.35)); S.aiMinHits = +$("sAiHits").value; S.aiMaxFps = +$("sAiFps").value; S.aiBackend = $("sAiBackend").value;
  S.aiImgsz = +$("sAiImgsz").value; S.aiColor = $("sAiColor").value; S.aiBeep = $("sAiBeep").checked; S.aiSnapshot = $("sAiSnap").checked; S.aiShowConf = $("sAiShowConf").checked;
  if (oldBackend !== S.aiBackend || oldSz !== S.aiImgsz) AI.load(true);
  const type = $("sTgtType").value || "colon"; S.targets[type] = S.targets[type] || {};
  for (const q of QI[type]) { const a = document.querySelector(`[data-tmin="${q.k}"]`).value, b = document.querySelector(`[data-tasp="${q.k}"]`).value; const mn = a === "" ? null : +a, asp = b === "" ? mn : +b; S.targets[type][q.k] = [mn, asp]; }
  Settings.save(S); fillLists(); updateHeader(); $("capRes").value = S.resolution; toast("Settings saved");
}
function keyCatcher(inputId, prop) {
  const el = $(inputId);
  el.onfocus = () => { el.value = "press a key…"; };
  el.onkeydown = e => { e.preventDefault(); S[prop] = e.key === " " ? "Space" : e.key; el.value = S[prop]; Settings.save(S); el.blur(); toast(`${prop === "captureKey" ? "Capture" : prop === "aiKey" ? "AI on/off" : "Record"} key set to ${S[prop]}`); AI.status(); };
  el.onblur = () => { el.value = S[prop] || (AI.DEF[prop] || ""); };
}

/* ============================ backup / demo ============================ */
async function backup(withImages) {
  const data = { app: "EndoQI Capture", version: 1, exported: new Date().toISOString(), settings: S, procedures: PROCS };
  if (withImages) {
    const all = await DB.all("images");
    data.images = await Promise.all(all.map(im => new Promise(r => { const fr = new FileReader(); fr.onload = () => r({ ...im, blob: undefined, data: fr.result }); fr.readAsDataURL(im.blob); })));
  }
  download(`endoqi_backup_${today()}${withImages ? "_with_images" : ""}.json`, JSON.stringify(data), "application/json");
}
async function restore(file) {
  let d; try { d = JSON.parse(await file.text()); } catch (e) { alert("Not a valid backup file."); return; }
  if (!Array.isArray(d.procedures)) { alert("Not an EndoQI backup."); return; }
  if (!confirm(`Restore ${d.procedures.length} procedures${d.images ? ` and ${d.images.length} images` : ""}? Records with the same ID are overwritten.`)) return;
  for (const p of d.procedures) await DB.put("procedures", p);
  if (d.images) for (const im of d.images) { const b = await (await fetch(im.data)).blob(); delete im.data; im.blob = b; await DB.put("images", im); }
  if (d.settings) { S = Object.assign({}, Settings.defaults, d.settings); Settings.save(S); }
  PROCS = await DB.all("procedures"); fillLists(); renderWorklist(); toast("Backup restored");
}
async function demo() {
  if (PROCS.length && !confirm("Add demo procedures to the existing data?")) return;
  let seed = 7; const rnd = () => (seed = (seed * 1664525 + 1013904223) % 4294967296) / 4294967296; const pick = a => a[Math.floor(rnd() * a.length)];
  const docs = [{ n: "Dr A (you)", adr: .34, wt: 8.6 }, { n: "Dr B", adr: .27, wt: 7.2 }];
  const sites = S.sites.slice(0, 2).length === 2 ? S.sites.slice(0, 2) : ["Centre 1", "Centre 2"];
  const mk = (type, i) => { const d = pick(docs); const date = addDays(today(), -Math.floor(rnd() * 540)); return { id: `DEMO-${type}-${i}`, type, site: rnd() < .25 ? sites[0] : sites[1], endoscopist: d.n, assistant: "", date, time: "10:00", uhid: "U" + (100000 + Math.floor(rnd() * 899999)), name: "Demo patient", age: 30 + Math.floor(rnd() * 50), sex: rnd() < .55 ? "M" : "F", phone: "", referrer: "", f: { asa: pick(["I", "II", "II", "III"]), sedation: pick(["conscious", "propofol", "propofol"]), consent: rnd() < .99 ? "yes" : "no", comfort: String(1 + Math.floor(rnd() * rnd() * 5)) }, timers: {}, status: "final", aes: [], fu24: { status: "ok", date }, fu30: daysSince(date) >= 30 ? { status: rnd() < .92 ? "ok" : "unreachable", date } : {}, videos: [], created: Date.now(), _d: d }; };
  const ae = (p, type, agree, cost) => p.aes.push({ id: uid("A"), type, timing: pick(["intra", "24h", "30d"]), date: p.date, asge: gradeRank(agree) >= 4 ? "severe" : gradeRank(agree) >= 2 ? "moderate" : "mild", agree, cost, econ: aigSuffix(cost, S.baselineCost), days: gradeRank(agree) >= 2 ? 1 + Math.floor(rnd() * 5) : 0, icu: gradeRank(agree) >= 4 ? 2 : 0, notes: "demo" });
  const out = [];
  for (let i = 0; i < 260; i++) { const p = mk("colon", i), f = p.f, d = p._d; f.indication = pick(["screening", "fit_positive", "surveillance", "diagnostic", "diagnostic", "therapeutic"]); f.cade = rnd() < .45 ? "yes" : "no"; if (f.cade === "yes") p.ai = { used: true, model: "demo", backend: "", alerts: Math.floor(rnd() * 6), alertsWithdrawal: 0, activeSecs: 600 + Math.floor(rnd() * 600), events: [] }; ["bbps_right", "bbps_transverse", "bbps_left"].forEach(k => f[k] = rnd() < .96 ? 2 + Math.floor(rnd() * 2) : 1); f.cecum_reached = rnd() < .95 ? "yes" : "no"; f.cecum_photo = f.cecum_reached === "yes" ? (rnd() < .94 ? "yes" : "no") : ""; const ad = rnd() < d.adr * (p.age > 50 ? 1.15 : .8) * (f.cade === "yes" ? 1.2 : 1) ? 1 + Math.floor(rnd() * rnd() * 3) : 0, ssl = rnd() < .07 ? 1 : 0, hp = rnd() < .2 ? 1 : 0; f.polyps_detected = ad + ssl + hp; f.polyps_removed = ad + ssl + hp; f.polyps_retrieved = f.polyps_removed ? f.polyps_removed - (rnd() < .04 ? 1 : 0) : ""; f.polyps_3_9 = f.polyps_removed ? Math.max(0, f.polyps_removed - (rnd() < .3 ? 1 : 0)) : ""; f.cold_snare_3_9 = f.polyps_3_9 ? f.polyps_3_9 - (rnd() < .15 ? 1 : 0) : ""; f.adenomas = f.polyps_removed ? ad : 0; f.ssl = f.polyps_removed ? ssl : 0; f.advanced_adenoma = ad && rnd() < .15 ? "yes" : "no"; f.histology_pending = "no"; f.withdrawal_min = Math.round((d.wt + (rnd() - .5) * 4 + (f.polyps_removed ? 5 : 0)) * 10) / 10; if (f.polyps_removed && rnd() < .012) ae(p, "Bleeding", pick(["II", "IIIa"]), 3000 * (2 + Math.floor(rnd() * 8))); if (rnd() < .002) ae(p, "Perforation", "IIIa", 3000 * 15); out.push(p); }
  for (let i = 0; i < 160; i++) { const p = mk("egd", i), f = p.f; f.indication = pick(["dyspepsia", "gerd", "dysphagia", "ugib", "anaemia", "barrett_surv", "varices", "coeliac", "eoe"]); f.first_diagnostic = rnd() < .7 ? "yes" : "no"; f.inspection_min = Math.round((5 + rnd() * 6) * 10) / 10; f.completed = rnd() < .98 ? "yes" : "no"; f.landmarks_n = 5 + Math.floor(rnd() * 7); f.barrett = f.indication === "barrett_surv" || rnd() < .04 ? "yes" : "no"; if (f.barrett === "yes") { if (rnd() < .8) { f.prague_c = 2; f.prague_m = 4; } f.seattle = rnd() < .7 ? "yes" : "no"; } f.esophagitis = rnd() < .15 ? "yes" : "no"; if (f.esophagitis === "yes" && rnd() < .85) f.la_grade = pick(["A", "B", "C"]); f.ulcer_bleed = f.indication === "ugib" && rnd() < .5 ? "yes" : "no"; if (f.ulcer_bleed === "yes") f.forrest = pick(["Ia", "Ib", "IIa", "IIb", "III"]); if (f.indication === "coeliac") f.duo_biopsies = rnd() < .75 ? 4 : 2; if (f.indication === "eoe") f.eso_biopsies = rnd() < .7 ? 6 : 3; if (rnd() < .004) ae(p, "Cardiopulmonary / sedation-related", "II", 3000); out.push(p); }
  for (let i = 0; i < 90; i++) { const p = mk("ercp", i), f = p.f; f.indication = pick(["cbd_stone", "cbd_stone", "cholangitis", "mal_dist", "mal_hilar", "benign_stricture", "stent_exchange"]); f.indication_ok = rnd() < .99 ? "yes" : "no"; f.native_papilla = f.indication === "stent_exchange" ? "no" : rnd() < .8 ? "yes" : "no"; f.normal_anatomy = "yes"; f.target_duct = "bile"; f.deep_cannulation = rnd() < .93 ? "yes" : "no"; f.cannulation_min = Math.round(rnd() * 12 * 10) / 10; f.nsaid = f.native_papilla === "yes" ? (rnd() < .88 ? "yes" : "no") : ""; f.pep_high_risk = rnd() < .2 ? "yes" : "no"; if (f.pep_high_risk === "yes") f.pd_stent = rnd() < .6 ? "yes" : "no"; f.antibiotic_indicated = rnd() < .3 ? "yes" : "no"; if (f.antibiotic_indicated === "yes") f.antibiotic_given = rnd() < .95 ? "yes" : "no"; f.sphincterotomy = rnd() < .7 ? "yes" : "no"; f.stones = /stone|cholangitis/.test(f.indication) ? "yes" : "no"; if (f.stones === "yes") f.stone_clearance = rnd() < .9 ? "yes" : "no"; f.fluoro_min = Math.round(rnd() * 10 * 10) / 10; f.radiation_documented = rnd() < .9 ? "yes" : "no"; f.fu_hospital_visit = p.fu30.status === "ok" ? (rnd() < .08 ? "yes" : "no") : ""; f.fu_biliary_intervention = p.fu30.status === "ok" ? (rnd() < .06 ? "yes" : "no") : ""; if (rnd() < .05) ae(p, "Post-ERCP pancreatitis", pick(["I", "II", "II", "IVa"]), 3000 * pick([1, 3, 8, 30])); if (f.sphincterotomy === "yes" && rnd() < .015) ae(p, "Bleeding", "IIIa", 3000 * 6); if (rnd() < .02) ae(p, "Cholangitis", "II", 3000 * 4); out.push(p); }
  for (let i = 0; i < 70; i++) { const p = mk("eus", i), f = p.f; f.indication = pick(["panc_solid", "panc_solid", "panc_cyst", "cbd_stone", "staging_eso", "staging_rectal", "sel", "drain_pfc", "drain_gb"]); f.indication_ok = "yes"; if (/panc_solid|sel|panc_cyst/.test(f.indication)) { f.tissue_acq = pick(["fna", "fnb", "fnb"]); f.needle = "22G"; f.passes = 2 + Math.floor(rnd() * 3); f.sample_adequate = rnd() < .9 ? "yes" : "no"; f.path_pending = "no"; f.diagnostic = rnd() < .84 ? "yes" : "no"; f.malignant = rnd() < .6 ? "yes" : "no"; } else f.tissue_acq = "none"; if (f.indication.startsWith("staging")) { f.tnm_documented = rnd() < .9 ? "yes" : "no"; f.t_stage = "T2"; f.n_stage = "N0"; } if (/^drain/.test(f.indication)) { f.technical_success = rnd() < .94 ? "yes" : "no"; f.clinical_success = rnd() < .88 ? "yes" : "no"; f.device = "LAMS"; } f.fu_hospital_visit = p.fu30.status === "ok" ? (rnd() < .06 ? "yes" : "no") : ""; if (/^panc/.test(f.indication) && rnd() < .02) ae(p, "Post-ERCP pancreatitis", "II", 3000 * 3); out.push(p); }
  for (const p of out) { delete p._d; await DB.put("procedures", p); }
  if (!S.endoscopists.length) S.endoscopists = docs.map(d => d.n); if (!S.hospital) S.hospital = "Demo Gastroenterology Centre"; S.sites = S.sites.length >= 2 ? S.sites : sites; Settings.save(S);
  PROCS = await DB.all("procedures"); fillLists(); updateHeader(); renderWorklist(); toast(`Demo data loaded (${out.length} procedures, no images)`);
}

/* ============================ help ============================ */
function renderHelp() {
  $("helpText").innerHTML = `<h2>EndoQI Capture — quick guide</h2>
  <h3>Hardware</h3><ul><li>Connect the video processor's HDMI or SDI output to a <b>USB capture card</b> (UVC class; for 4K choose a USB 3.0 card rated for 2160p). The card appears as a camera.</li>
  <li>Foot pedal: most USB foot pedals act as a keyboard. Set the pedal's key in <i>Settings → Capture key</i>.</li>
  <li>Use Chrome or Edge. For the most reliable camera access run <code>start-endoqi</code> (it opens the app on http://localhost), or open <code>index.html</code> directly.</li></ul>
  <h3>Workflow</h3><ol><li><b>Worklist → New procedure</b>: patient, procedure type, centre, endoscopist.</li>
  <li><b>Capture</b>: start video, then capture images (button, ${esc(S.captureKey)} or pedal). Each image is tagged with a landmark, and auto-advance moves to the next station. Record video with ${esc(S.recordKey)}.</li>
  <li>Press the <b>timers</b>. Colonoscopy: insertion, caecum reached, scope out → withdrawal time. EGD: start/end → inspection time. ERCP: papilla reached → deep cannulation → time to cannulation.</li>
  <li><b>Report</b>: complete the structured fields (fields marked * feed the quality indicators), choose the images, then <b>Finalise</b> and <b>Print / PDF</b>.</li>
  <li><b>Follow-up</b>: 24-hour review and 30-day telephone call for every patient (AIG audit model). Record any event with an AGREE grade; enter the extra cost and the app adds the AIG economic suffix (α–ε).</li>
  <li><b>Quality</b>: indicators per endoscopist and centre against ASGE/ACG and ESGE targets, plus ADR funnel plot, cumulative (VLAD) charts, AE matrix and exports.</li></ol>
  <h3>AI polyp detection (CADe)</h3><ul><li>Load a polyp-detection model once in <i>Settings → AI polyp detection</i> (train it with the kit in <code>ai-training/</code>). It stays on this computer.</li>
  <li>On the Capture screen press <b>AI detection</b> or ${esc(AI.cfg("aiKey"))}. A green box appears around anything the model thinks is a polyp. A box needs to be seen in ${esc(AI.cfg("aiMinHits"))} consecutive frames before it shows, which cuts down flicker.</li>
  <li>Each new box counts as one <b>AI alert</b> for the open procedure; alerts after "Caecum reached" count as withdrawal alerts. After 30 s of AI use in a colonoscopy the report's <i>AI / CADe used</i> field is set to Yes, and the Quality tab compares ADR with and without AI.</li>
  <li><b>Open video file…</b> plays a recorded procedure so you can review it with the AI, test a new model, or teach.</li>
  <li>The AI is an aid, not a diagnosis. It misses polyps and raises false alarms (bubbles, folds, stool, the scope's own tools). Keep a careful withdrawal technique. It is not a cleared medical device.</li></ul>
  <h3>AGREE classification (Nass et al., Endoscopy 2022) — summary</h3><ul>${AGREE.map(a => `<li>${esc(a[1])}</li>`).join("")}</ul>
  <p class="help">Summarised wording; check the original paper for full definitions.</p>
  <h3>AIG-AGREE economic suffix (Katrevula et al., Endosc Int Open 2024, AIG Hyderabad)</h3><p>The extra cost caused by the event is divided by the baseline (default ${esc(S.currency)}${S.baselineCost}, one day of shared room with IV fluids and drugs): α ≈1×, β 2–5×, γ 6–20×, δ 21–50×, ε >50×. Example: AGREE IIIa-β.</p>
  <h3>Quality indicator sources</h3><ul><li>Colonoscopy: ASGE/ACG 2024 (Rex et al.)</li><li>ERCP: ASGE/ACG 2026 (Anderson et al., Am J Gastroenterol 2026): 13 indicators</li><li>Upper GI: ESGE 2016 performance measures and ASGE/ACG 2025. Targets marked "verify" need checking against the full text.</li><li>EUS: ACG/ASGE 2025 update. Targets are unit defaults marked "verify".</li></ul>
  <h3>Important</h3><p>EndoQI Capture is a prototype for quality improvement, audit and teaching. It is <b>not a certified medical device</b>. Before you use it to issue clinical reports or as the primary image archive, validate it locally, and check the regulatory requirements (in India, the CDSCO Medical Device Rules) and your hospital's IT and data-protection policies. Data is stored only in this browser: <b>back up regularly</b>.</p>`;
}

/* ============================ init & events ============================ */
async function init() {
  await DB.open(); PROCS = await DB.all("procedures");
  fillLists(); renderHelp();
  $("capRes").value = S.resolution; $("capFps").value = String(S.fps);
  $("nav").onclick = e => { const b = e.target.closest("button"); if (b) showTab(b.dataset.tab); };
  $("btnNew").onclick = newProcDialog;
  $("dlgNew").addEventListener("close", () => { const v = $("dlgNew").returnValue; if (v === "capture" || v === "report") createProc(Object.fromEntries(new FormData($("newForm"))), v); });
  ["wlType", "wlSite", "wlStatus"].forEach(i => $(i).onchange = renderWorklist); $("wlSearch").oninput = renderWorklist;
  document.body.addEventListener("click", async e => {
    const t = e.target, d = t.dataset || {};
    if (d.cap) await openProc(d.cap, "capture");
    else if (d.rep) await openProc(d.rep, "report");
    else if (d.prt) await printReport(d.prt);
    else if (d.del) { if (confirm("Delete this procedure and its images?")) { for (const im of await DB.imagesFor(d.del)) await DB.del("images", im.id); await DB.del("procedures", d.del); PROCS = PROCS.filter(p => p.id !== d.del); if (CUR && CUR.id === d.del) { CUR = null; IMGS = []; AI.procChanged(); } renderWorklist(); updateHeader(); } }
    else if (d.fu) { const [w, s, id] = d.fu.split("|"); await doFollowup(w, s, id); if ($("report").classList.contains("active") && CUR && CUR.id === id) renderRepFu(); }
    else if (d.timer) pressTimer(d.timer);
    else if (d.aedel != null && t.closest("#aeList")) { if (confirm("Delete this adverse event?")) { CUR.aes.splice(+d.aedel, 1); await saveCur(true); renderAEs(); } }
    else if (d.period) { const to = today(); $("qTo").value = to; $("qFrom").value = addMonths(to, -(+d.period)); renderQuality(); }
  });
  ["capGallery", "repGallery"].forEach(g => { $(g).addEventListener("change", galleryEvent); $(g).addEventListener("click", galleryEvent); });
  $("btnStartVideo").onclick = startVideo; $("capDevice").onchange = () => CAP.stream && startVideo(); $("capRes").onchange = () => CAP.stream && startVideo(); $("capFps").onchange = () => CAP.stream && startVideo();
  $("btnCapture").onclick = () => captureImage(); $("btnAI").onclick = () => AI.toggle();
  $("capFile").onchange = e => { openVideoFile(e.target.files[0]); e.target.value = ""; };
  $("sAiFile").onchange = async e => { const f = e.target.files[0]; e.target.value = ""; if (!f) return; const ok = await AI.saveModelFile(f); toast(ok ? "AI model loaded and tested" : "Model could not be loaded – see message"); renderSettings(); };
  $("sAiRemove").onclick = async () => { if (confirm("Remove the stored AI model from this computer?")) { if (AI.enabled) await AI.setEnabled(false); await AI.removeModel(); renderSettings(); } }; $("btnRecord").onclick = toggleRecord; $("btnToReport").onclick = () => showTab("report");
  document.addEventListener("keydown", e => {
    const typing = /INPUT|TEXTAREA|SELECT/.test(document.activeElement.tagName) && !/^F\d+$/.test(e.key);
    if (typing || document.querySelector("dialog[open]")) return;
    const k = e.key === " " ? "Space" : e.key;
    if (k === S.captureKey) { e.preventDefault(); captureImage(); } else if (k === S.recordKey) { e.preventDefault(); toggleRecord(); } else if (k === AI.cfg("aiKey")) { e.preventDefault(); AI.toggle(); }
  });
  ["repPatient", "repCommon", "repSpecific", "repOutcome"].forEach(id => { $(id).addEventListener("input", onReportInput); $(id).addEventListener("change", onReportInput); });
  $("btnFinal").onclick = finalise; $("btnPrint").onclick = () => printReport(); $("btnRepCapture").onclick = () => showTab("capture");
  $("aeForm").onsubmit = addAE;
  ["qType", "qFrom", "qTo", "qSite", "qEndo", "vladMetric"].forEach(i => $(i).onchange = renderQuality);
  $("qTo").value = today(); $("qFrom").value = addMonths(today(), -12);
  $("btnExportType").onclick = exportType; $("btnExportQA").onclick = exportQA; $("btnExportAE").onclick = exportAE;
  $("sTgtType").onchange = renderTargets; $("btnSaveSettings").onclick = saveSettings;
  keyCatcher("sCapKey", "captureKey"); keyCatcher("sRecKey", "recordKey"); keyCatcher("sAiKey", "aiKey");
  $("sLogo").onchange = e => { const f = e.target.files[0]; if (!f) return; const fr = new FileReader(); fr.onload = () => { S.logo = fr.result; Settings.save(S); toast("Logo saved"); }; fr.readAsDataURL(f); };
  $("sFolder").onclick = async () => { if (!window.showDirectoryPicker) { alert("Folder selection needs Chrome or Edge. Videos will go to Downloads."); return; } try { CAP.dir = await showDirectoryPicker({ mode: "readwrite" }); $("sFolderName").textContent = "Videos will be saved to: " + CAP.dir.name + " (re-select after restarting the browser)"; } catch (e) { } };
  $("btnBackup").onclick = () => backup(false); $("btnBackupImg").onclick = () => backup(true);
  $("restoreFile").onchange = e => { if (e.target.files[0]) restore(e.target.files[0]); e.target.value = ""; };
  $("btnDemo").onclick = demo;
  $("btnWipe").onclick = async () => { if (confirm("Delete ALL procedures and images from this computer? Make a backup first.") && confirm("Really delete everything?")) { await DB.clear("procedures"); await DB.clear("images"); PROCS = []; CUR = null; IMGS = []; AI.procChanged(); renderWorklist(); updateHeader(); toast("All data deleted"); } };
  if (navigator.mediaDevices && navigator.mediaDevices.addEventListener) navigator.mediaDevices.addEventListener("devicechange", listDevices);
  listDevices(); setInterval(tickOverlay, 500); updateHeader(); renderWorklist();
  AI.init();
}
init();
