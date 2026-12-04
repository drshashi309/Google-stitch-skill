/* EndoQI Capture - local storage (IndexedDB). Everything stays on this computer. */
"use strict";
const DB = (() => {
  let db;
  function open() {
    return new Promise((res, rej) => {
      const r = indexedDB.open("endoqi", 2);
      r.onupgradeneeded = e => {
        const d = r.result;
        if (e.oldVersion < 1) {
          d.createObjectStore("procedures", { keyPath: "id" });
          const im = d.createObjectStore("images", { keyPath: "id" });
          im.createIndex("proc", "procId");
        }
        if (e.oldVersion < 2) d.createObjectStore("models", { keyPath: "id" });   // AI polyp-detection model (v2)
      };
      r.onsuccess = () => { db = r.result; res(db); };
      r.onerror = () => rej(r.error);
    });
  }
  const tx = (store, mode) => db.transaction(store, mode).objectStore(store);
  const wrap = req => new Promise((res, rej) => { req.onsuccess = () => res(req.result); req.onerror = () => rej(req.error); });
  return {
    open,
    all: store => wrap(tx(store, "readonly").getAll()),
    get: (store, id) => wrap(tx(store, "readonly").get(id)),
    put: (store, obj) => wrap(tx(store, "readwrite").put(obj)),
    del: (store, id) => wrap(tx(store, "readwrite").delete(id)),
    imagesFor: procId => wrap(tx("images", "readonly").index("proc").getAll(procId)),
    clear: store => wrap(tx(store, "readwrite").clear())
  };
})();

const Settings = {
  key: "endoqi.settings",
  defaults: {
    hospital: "", address: "", phone: "", logo: "", sites: ["Centre 1", "Centre 2"], endoscopists: [],
    resolution: "1920x1080", fps: 30, imageFormat: "jpeg", jpegQuality: 0.92, captureKey: "F8", recordKey: "F9",
    adrMinAge: 45, adrScope: "all", minN: 75, adrMinN: 100, baselineCost: 3000, currency: "₹",
    targets: {}, reportImages: 6
  },
  load() { try { return Object.assign({}, this.defaults, JSON.parse(localStorage.getItem(this.key)) || {}); } catch (e) { return Object.assign({}, this.defaults); } },
  save(s) { localStorage.setItem(this.key, JSON.stringify(s)); }
};
