(() => {
  "use strict";

  const DB_NAME = "velocity-cerebras";
  const DB_VERSION = 1;
  const META_STORE = "conversationMeta";
  const CHAT_STORE = "conversations";
  const KEY_PLACEHOLDER = "PASTE_YOUR_CEREBRAS_API_KEY_HERE";
  const API_KEY_STORAGE = "dkchatebras.cerebrasApiKey";
  const API_KEY_STATUS_STORAGE = "dkchatebras.cerebrasApiKeyStatus";
  const MODELS = ["gpt-oss-120b", "gemma-4-31b"];
  const COLLAPSE_BREAKPT = 740;

  const themeKey = "dkchatebras.theme";
  const lightTheme = document.getElementById("light-theme");
  const systemMedia = lightTheme.media;
  const picker = document.querySelector(".theme-picker");
  const themeColor = document.querySelector('meta[name="theme-color"]');
  try {
    const saved = localStorage.getItem(themeKey);
    for (const radio of picker.querySelectorAll("input")) {
      if (radio.value === saved) radio.checked = true;
    }
  } catch { /* Storage may be disabled. */ }

  function applyTheme() {
    const choice = picker.querySelector(":checked").value;
    const media = choice === "system" ? systemMedia : choice === "light" ? "all" : "not all";
    lightTheme.media = media;
    themeColor.media = media;
  }
  picker.addEventListener("change", event => {
    applyTheme();
    try { localStorage.setItem(themeKey, event.target.value); } catch { /* Session only. */ }
  });
  applyTheme();

  // Span bitflags matching Zig markdown.zig
  const SPAN_STRONG     = 1 << 6;
  const SPAN_EMPHASIS   = 1 << 7;
  const SPAN_STRIKE     = 1 << 8;
  const SPAN_CODE       = 1 << 9;
  const SPAN_CODE_BLOCK = 1 << 10;
  const SPAN_LINK       = 1 << 13;

  // Block kinds matching Zig markdown.zig
  const BLK_PARAGRAPH = 0;
  const BLK_HEADING   = 1;
  const BLK_CODE      = 2;
  const BLK_QUOTE     = 3;
  const BLK_LIST      = 4;
  const BLK_HR        = 5;
  const BLK_TABLE     = 6;
  const BLK_EMPTY     = 7;

  const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const SVG_NS = "http://www.w3.org/2000/svg";
  const TEXT_ENCODER = new TextEncoder();
  const TEXT_DECODER = new TextDecoder();

  const config = window.CEREBRAS_CONFIG || {};
  const el = {
    appShell: document.getElementById("app-shell"),
    brandHome: document.getElementById("brand-home"),
    chatStage: document.getElementById("chat-stage"),
    chatTitle: document.getElementById("chat-title"),
    composer: document.getElementById("composer"),
    deleteCurrent: document.getElementById("delete-current"),
    emptyState: document.getElementById("empty-state"),
    footerDot: document.getElementById("footer-dot"),
    footerModel: document.getElementById("footer-model"),
    footerStatus: document.getElementById("footer-status"),
    historyList: document.getElementById("history-list"),
    keyBtn: document.getElementById("key-btn"),
    keyCancel: document.getElementById("key-cancel"),
    keyDot: document.getElementById("key-dot"),
    keyForm: document.getElementById("key-form"),
    keyInput: document.getElementById("key-input"),
    keyModal: document.getElementById("key-modal"),
    keyPeek: document.getElementById("key-peek"),
    keyRemove: document.getElementById("key-remove"),
    messages: document.getElementById("messages"),
    modelBtn: document.getElementById("model-btn"),
    modelLabel: document.getElementById("model-label"),
    modelMenu: document.getElementById("model-menu"),
    newChat: document.getElementById("new-chat"),
    prompt: document.getElementById("prompt"),
    send: document.getElementById("send"),
    sidebar: document.getElementById("sidebar"),
    sidebarFooter: document.getElementById("sidebar-footer"),
    sidebarScrim: document.getElementById("sidebar-scrim"),
    suggestions: document.getElementById("suggestions"),
    toast: document.getElementById("toast"),
    toggleSidebar: document.getElementById("toggle-sidebar"),
  };

  let dbPromise = null;
  let wasmPromise = null;
  let wasmExports = null;
  let summaries = [];
  let activeChat = null;
  let activeModel = MODELS[0];
  let activeLoadId = 0;
  let requestController = null;
  let toastTimer = 0;
  let pendingPromptAfterKey = "";
  const deletedChatIds = new Set();

  // ---- Native Zig WebAssembly Markdown Engine (zero third-party JS, zero innerHTML) ----
  async function loadWasmEngine() {
    if (wasmExports) return wasmExports;
    if (!wasmPromise) {
      wasmPromise = (async () => {
        const res = await fetch("dkmd.wasm");
        if (!res.ok) throw new Error(`dkmd.wasm HTTP ${res.status}`);
        let inst;
        if (WebAssembly.instantiateStreaming) {
          try {
            ({ instance: inst } = await WebAssembly.instantiateStreaming(res.clone()));
          } catch {
            ({ instance: inst } = await WebAssembly.instantiate(await res.arrayBuffer()));
          }
        } else {
          ({ instance: inst } = await WebAssembly.instantiate(await res.arrayBuffer()));
        }
        wasmExports = inst.exports;
        return wasmExports;
      })().catch((err) => {
        wasmPromise = null;
        throw err;
      });
    }
    return wasmPromise;
  }

  function decodeWasmDoc(exports, source) {
    const encoded = TEXT_ENCODER.encode(source);
    const inPtr = exports.dk_alloc(encoded.length);
    if (encoded.length > 0 && inPtr === 0) return null;
    if (encoded.length > 0) {
      new Uint8Array(exports.memory.buffer, inPtr, encoded.length).set(encoded);
    }
    const outPtr = exports.dk_parse(inPtr, encoded.length);
    const outLen = exports.dk_out_len();
    if (!outPtr || outLen < 20) return null;

    const buf = exports.memory.buffer;
    const dv = new DataView(buf, outPtr, outLen);
    const textLen = dv.getUint32(0, true);
    const urlsLen = dv.getUint32(4, true);
    const spanCount = dv.getUint32(8, true);
    const blockCount = dv.getUint32(12, true);
    const cellCount = dv.getUint32(16, true);

    const text = textLen > 0 ? TEXT_DECODER.decode(new Uint8Array(buf, outPtr + 20, textLen)) : "";
    const urlsOff = outPtr + 20 + textLen;
    const spansOff = 20 + textLen + urlsLen;
    const blocksOff = spansOff + spanCount * 20;
    const cellsOff = blocksOff + blockCount * 32;

    const spans = new Uint32Array(spanCount * 5);
    for (let i = 0; i < spanCount; i++) {
      const o = spansOff + i * 20;
      const k = i * 5;
      spans[k]     = dv.getUint32(o, true);
      spans[k + 1] = dv.getUint32(o + 4, true);
      spans[k + 2] = dv.getUint32(o + 8, true);
      spans[k + 3] = dv.getUint32(o + 12, true);
      spans[k + 4] = dv.getUint32(o + 16, true);
    }

    const blocks = new Uint32Array(blockCount * 8);
    for (let i = 0; i < blockCount; i++) {
      const o = blocksOff + i * 32;
      const k = i * 8;
      blocks[k]     = dv.getUint32(o, true);
      blocks[k + 1] = dv.getUint32(o + 4, true);
      blocks[k + 2] = dv.getUint32(o + 8, true);
      blocks[k + 3] = dv.getUint32(o + 12, true);
      blocks[k + 4] = dv.getUint32(o + 16, true);
      blocks[k + 5] = dv.getUint32(o + 20, true);
      blocks[k + 6] = dv.getUint32(o + 24, true);
      blocks[k + 7] = dv.getUint32(o + 28, true);
    }

    const cells = new Uint32Array(cellCount * 2);
    for (let i = 0; i < cellCount; i++) {
      const o = cellsOff + i * 8;
      cells[i * 2]     = dv.getUint32(o, true);
      cells[i * 2 + 1] = dv.getUint32(o + 4, true);
    }

    const urlsBytes = urlsLen > 0 ? new Uint8Array(buf, urlsOff, urlsLen).slice() : new Uint8Array(0);
    return { text, urlsBytes, spanCount, spans, blockCount, blocks, cellCount, cells };
  }

  function filterStreamChunk(chunk) {
    if (!chunk) return "";
    if (wasmExports) {
      const encoded = TEXT_ENCODER.encode(chunk);
      const inPtr = wasmExports.dk_alloc(encoded.length);
      if (encoded.length === 0) return "";
      if (inPtr !== 0) {
        new Uint8Array(wasmExports.memory.buffer, inPtr, encoded.length).set(encoded);
        const outPtr = wasmExports.dk_filter_stream(inPtr, encoded.length);
        const outLen = wasmExports.dk_out_len();
        if (outPtr && outLen > 0) {
          return TEXT_DECODER.decode(new Uint8Array(wasmExports.memory.buffer, outPtr, outLen));
        }
        return "";
      }
    }
    return chunk.replace(/[\uFE0F\uFE0E\u200D\u200B\u200C]/g, "").replace(/\u20E3/g, ".");
  }

  function poolString(urlsBytes, off, len) {
    if (len <= 0 || off + len > urlsBytes.length) return "";
    return TEXT_DECODER.decode(urlsBytes.subarray(off, off + len));
  }

  function isSafeUrl(url) {
    return /^https?:\/\//i.test(url) || /^mailto:/i.test(url);
  }

  // Safely builds inline DOM nodes using textContent only (zero innerHTML / XSS-proof).
  function appendInlineRange(parent, doc, start, end) {
    if (start >= end) return;
    // Collect span boundaries inside [start, end]
    const pts = [start, end];
    for (let i = 0; i < doc.spanCount; i++) {
      const k = i * 5;
      const ss = doc.spans[k];
      const se = doc.spans[k + 1];
      if (se <= start || ss >= end) continue;
      const cs = ss > start ? ss : start;
      const ce = se < end ? se : end;
      if (cs > start && cs < end) pts.push(cs);
      if (ce > start && ce < end) pts.push(ce);
    }
    pts.sort((a, b) => a - b);

    for (let p = 0; p + 1 < pts.length; p++) {
      const a = pts[p];
      const b = pts[p + 1];
      if (a >= b) continue;

      let flags = 0;
      let linkUrl = "";
      for (let i = 0; i < doc.spanCount; i++) {
        const k = i * 5;
        if (a >= doc.spans[k] && b <= doc.spans[k + 1]) {
          const f = doc.spans[k + 2];
          flags |= f;
          if ((f & SPAN_LINK) && !linkUrl) {
            linkUrl = poolString(doc.urlsBytes, doc.spans[k + 3], doc.spans[k + 4]);
          }
        }
      }

      const slice = doc.text.slice(a, b);
      let node = document.createTextNode(slice);

      if ((flags & SPAN_CODE) && !(flags & SPAN_CODE_BLOCK)) {
        const code = document.createElement("code");
        code.className = "md-inline-code";
        code.append(node);
        node = code;
      }
      if (flags & SPAN_STRONG) {
        const s = document.createElement("strong");
        s.append(node);
        node = s;
      }
      if (flags & SPAN_EMPHASIS) {
        const e = document.createElement("em");
        e.append(node);
        node = e;
      }
      if (flags & SPAN_STRIKE) {
        const d = document.createElement("del");
        d.append(node);
        node = d;
      }
      if ((flags & SPAN_LINK) && isSafeUrl(linkUrl)) {
        const link = document.createElement("a");
        link.className = "md-link";
        link.href = linkUrl;
        link.target = "_blank";
        link.rel = "noopener noreferrer";
        link.append(node);
        node = link;
      }
      parent.append(node);
    }
  }

  function renderDocToFragment(doc) {
    const frag = document.createDocumentFragment();
    let hasContent = false;

    for (let bi = 0; bi < doc.blockCount; bi++) {
      const k = bi * 8;
      const kind = doc.blocks[k];
      const bStart = doc.blocks[k + 1];
      const bEnd = doc.blocks[k + 2];
      const level = doc.blocks[k + 3];
      const langOff = doc.blocks[k + 4];
      const langLen = doc.blocks[k + 5];
      const cellStart = doc.blocks[k + 6];
      const rc = doc.blocks[k + 7];
      const numRows = rc & 0xFFFF;
      const numCols = (rc >>> 16) & 0xFFFF;

      if (kind === BLK_EMPTY) {
        if (hasContent) {
          const sp = document.createElement("div");
          sp.className = "md-spacer";
          frag.append(sp);
        }
      } else if (kind === BLK_HEADING) {
        const lv = Math.max(1, Math.min(6, level || 1));
        const h = document.createElement(`h${lv}`);
        h.className = `md-h md-h${lv}`;
        appendInlineRange(h, doc, bStart, bEnd);
        frag.append(h);
        hasContent = true;
      } else if (kind === BLK_CODE) {
        const box = document.createElement("div");
        box.className = "md-code-block";
        const lang = poolString(doc.urlsBytes, langOff, langLen);
        if (lang) {
          const hdr = document.createElement("div");
          hdr.className = "md-code-lang";
          hdr.textContent = lang;
          box.append(hdr);
        }
        const pre = document.createElement("pre");
        const code = document.createElement("code");
        code.textContent = level > 0 ? doc.text.slice(bStart, bEnd) : "";
        pre.append(code);
        box.append(pre);
        frag.append(box);
        hasContent = true;
      } else if (kind === BLK_QUOTE) {
        const q = document.createElement("blockquote");
        q.className = "md-quote";
        if (level > 1) q.style.marginLeft = `${(level - 1) * 10}px`;
        appendInlineRange(q, doc, bStart, bEnd);
        frag.append(q);
        hasContent = true;
      } else if (kind === BLK_LIST) {
        const item = document.createElement("div");
        item.className = "md-list-item";
        if (level > 0) item.style.paddingLeft = `${10 + level * 8}px`;
        appendInlineRange(item, doc, bStart, bEnd);
        frag.append(item);
        hasContent = true;
      } else if (kind === BLK_HR) {
        const hr = document.createElement("hr");
        hr.className = "md-hr";
        frag.append(hr);
        hasContent = true;
      } else if (kind === BLK_TABLE && numRows > 0 && numCols > 0) {
        const wrap = document.createElement("div");
        wrap.className = "md-table-wrap";
        const tbl = document.createElement("table");
        tbl.className = "md-table";
        const thead = document.createElement("thead");
        const tbody = document.createElement("tbody");

        for (let r = 0; r < numRows; r++) {
          const tr = document.createElement("tr");
          for (let c = 0; c < numCols; c++) {
            const ci = (cellStart + r * numCols + c) * 2;
            const cellEl = document.createElement(r === 0 ? "th" : "td");
            appendInlineRange(cellEl, doc, doc.cells[ci], doc.cells[ci + 1]);
            tr.append(cellEl);
          }
          if (r === 0) thead.append(tr);
          else tbody.append(tr);
        }
        tbl.append(thead, tbody);
        wrap.append(tbl);
        frag.append(wrap);
        hasContent = true;
      } else {
        const p = document.createElement("p");
        p.className = "md-p";
        appendInlineRange(p, doc, bStart, bEnd);
        frag.append(p);
        hasContent = true;
      }
    }
    return frag;
  }

  async function renderMarkdown(element, source) {
    try {
      const exports = await loadWasmEngine();
      if (!element.isConnected) return;
      const shouldFollow = isNearBottom();
      const doc = decodeWasmDoc(exports, source);
      if (!doc) return;
      const frag = renderDocToFragment(doc);
      element.replaceChildren(frag);
      element.classList.add("markdown");
      if (shouldFollow && element.isConnected) requestAnimationFrame(scrollToBottom);
    } catch (err) {
      console.error("Wasm Markdown render failed", err);
    }
  }

  // ---- API Key Storage (100% compatible with previous Web version) ----
  function isValidApiKey(value) {
    return typeof value === "string" && value.trim() !== "" && value.trim() !== KEY_PLACEHOLDER;
  }

  function getStoredApiKey() {
    try {
      const k = localStorage.getItem(API_KEY_STORAGE);
      return isValidApiKey(k) ? k.trim() : "";
    } catch {
      return "";
    }
  }

  function getApiKey() {
    const stored = getStoredApiKey();
    if (stored) return stored;
    try {
      if (localStorage.getItem(API_KEY_STATUS_STORAGE) === "removed") return "";
    } catch {}
    return isValidApiKey(config.apiKey) ? config.apiKey.trim() : "";
  }

  function hasApiKey() {
    return Boolean(getApiKey());
  }

  function storeApiKey(apiKey) {
    localStorage.setItem(API_KEY_STORAGE, apiKey.trim());
    localStorage.setItem(API_KEY_STATUS_STORAGE, "stored");
  }

  function removeApiKey() {
    localStorage.removeItem(API_KEY_STORAGE);
    localStorage.setItem(API_KEY_STATUS_STORAGE, "removed");
  }

  function migrateConfiguredApiKey() {
    if (getStoredApiKey() || !isValidApiKey(config.apiKey)) return;
    try {
      if (localStorage.getItem(API_KEY_STATUS_STORAGE) !== "removed") storeApiKey(config.apiKey);
    } catch {}
  }

  function updateStatusIndicators() {
    const ready = hasApiKey();
    el.keyDot.classList.toggle("ready", ready);
    el.footerDot.classList.toggle("ready", ready);
    el.footerStatus.textContent = ready ? "Cerebras Ready" : "API Key Needed";
    el.footerModel.textContent = activeModel;
    el.modelLabel.textContent = activeModel;
    el.chatTitle.textContent = activeChat && activeChat.messages.length ? activeChat.title : "DKChatebras";
    el.deleteCurrent.disabled = !activeChat || !activeChat.messages.length || Boolean(requestController);
  }

  // ---- Toast ----
  function showToast(message) {
    if (!message) return;
    window.clearTimeout(toastTimer);
    el.toast.textContent = message;
    el.toast.classList.add("show");
    toastTimer = window.setTimeout(() => el.toast.classList.remove("show"), 3500);
  }

  // ---- IndexedDB History (100% compatible with previous Web version) ----
  function openDatabase() {
    if (!dbPromise) {
      dbPromise = new Promise((resolve, reject) => {
        const req = indexedDB.open(DB_NAME, DB_VERSION);
        req.onupgradeneeded = () => {
          const db = req.result;
          if (!db.objectStoreNames.contains(META_STORE)) {
            const meta = db.createObjectStore(META_STORE, { keyPath: "id" });
            meta.createIndex("updatedAt", "updatedAt");
          }
          if (!db.objectStoreNames.contains(CHAT_STORE)) {
            db.createObjectStore(CHAT_STORE, { keyPath: "id" });
          }
        };
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
      });
    }
    return dbPromise;
  }

  function reqResult(req) {
    return new Promise((resolve, reject) => {
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
  }

  function txDone(tx) {
    return new Promise((resolve, reject) => {
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error);
    });
  }

  async function readSummaries() {
    const db = await openDatabase();
    const tx = db.transaction(META_STORE, "readonly");
    const list = await reqResult(tx.objectStore(META_STORE).getAll());
    return list.sort((a, b) => b.updatedAt - a.updatedAt);
  }

  async function readChat(id) {
    const db = await openDatabase();
    const tx = db.transaction(CHAT_STORE, "readonly");
    return reqResult(tx.objectStore(CHAT_STORE).get(id));
  }

  async function persistChat(chat) {
    const db = await openDatabase();
    const tx = db.transaction([META_STORE, CHAT_STORE], "readwrite");
    tx.objectStore(META_STORE).put({
      id: chat.id,
      title: chat.title,
      model: chat.model || activeModel,
      createdAt: chat.createdAt,
      updatedAt: chat.updatedAt,
      messageCount: chat.messages.length,
    });
    tx.objectStore(CHAT_STORE).put({
      ...chat,
      model: chat.model || activeModel,
      messages: chat.messages.map(({ role, content }) => ({ role, content })),
    });
    await txDone(tx);
  }

  async function removeStoredChat(id) {
    const db = await openDatabase();
    const tx = db.transaction([META_STORE, CHAT_STORE], "readwrite");
    tx.objectStore(META_STORE).delete(id);
    tx.objectStore(CHAT_STORE).delete(id);
    await txDone(tx);
  }

  // ---- Helpers ----
  function makeId() {
    return crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random().toString(16).slice(2)}`;
  }

  function createChat() {
    const now = Date.now();
    return { id: makeId(), title: "New chat", model: activeModel, createdAt: now, updatedAt: now, messages: [] };
  }

  function titleFrom(text) {
    const oneLine = text.replace(/\s+/g, " ").trim();
    return oneLine.length > 48 ? oneLine.slice(0, 48).trim() : oneLine;
  }

  function formatTimestamp(ms) {
    if (!ms) return "";
    const d = new Date(ms);
    if (Number.isNaN(d.getTime())) return "";
    const hh = String(d.getHours()).padStart(2, "0");
    const mm = String(d.getMinutes()).padStart(2, "0");
    return `${MONTHS[d.getMonth()]} ${d.getDate()} \u00B7 ${hh}:${mm}`;
  }

  function makeSvg(pathData) {
    const svg = document.createElementNS(SVG_NS, "svg");
    svg.setAttribute("viewBox", "0 0 24 24");
    svg.setAttribute("aria-hidden", "true");
    const path = document.createElementNS(SVG_NS, "path");
    path.setAttribute("d", pathData);
    svg.append(path);
    return svg;
  }

  function isNearBottom() {
    const s = el.chatStage;
    return s.scrollHeight - s.scrollTop - s.clientHeight < 48;
  }

  function scrollToBottom() {
    el.chatStage.scrollTop = el.chatStage.scrollHeight;
  }

  // ---- Sidebar & History ----
  function isNarrow() {
    return window.innerWidth <= COLLAPSE_BREAKPT;
  }

  function closeMobileSidebar() {
    el.sidebar.classList.remove("open");
    el.sidebarScrim.hidden = true;
  }

  function toggleSidebar() {
    if (isNarrow()) {
      const opening = !el.sidebar.classList.contains("open");
      el.sidebar.classList.toggle("open", opening);
      el.sidebarScrim.hidden = !opening;
    } else {
      el.appShell.classList.toggle("sidebar-hidden");
    }
  }

  function updateSummary(chat) {
    const s = {
      id: chat.id,
      title: chat.title,
      model: chat.model || activeModel,
      createdAt: chat.createdAt,
      updatedAt: chat.updatedAt,
      messageCount: chat.messages.length,
    };
    summaries = [s, ...summaries.filter((item) => item.id !== chat.id)]
      .sort((a, b) => b.updatedAt - a.updatedAt);
    renderHistory();
  }

  function renderHistory() {
    const frag = document.createDocumentFragment();
    if (!summaries.length) {
      const p = document.createElement("p");
      p.className = "empty-history";
      p.textContent = "No chats yet";
      frag.append(p);
    } else {
      for (const s of summaries) {
        const row = document.createElement("div");
        const isActive = activeChat?.id === s.id;
        row.className = `history-row${isActive ? " active" : ""}`;

        const btn = document.createElement("button");
        btn.type = "button";
        btn.className = "history-item";
        btn.dataset.chatId = s.id;
        btn.title = s.title;

        const title = document.createElement("span");
        title.className = "history-item-title";
        title.textContent = s.title;

        const sub = document.createElement("span");
        sub.className = "history-item-sub";
        sub.textContent = formatTimestamp(s.updatedAt) || s.model || activeModel;

        btn.append(title, sub);

        const del = document.createElement("button");
        del.type = "button";
        del.className = "delete-chat";
        del.dataset.deleteId = s.id;
        del.setAttribute("aria-label", `Delete ${s.title}`);
        del.append(makeSvg("M4 6.5h16M9 4h6M6.5 7l1 13h9l1-13M10.5 10.5v6M13.5 10.5v6"));

        row.append(btn, del);
        frag.append(row);
      }
    }
    el.historyList.replaceChildren(frag);
  }

  // ---- Model Menu ----
  function renderModelMenu() {
    const frag = document.createDocumentFragment();
    for (const m of MODELS) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.role = "option";
      const sel = m === activeModel;
      btn.className = `model-option${sel ? " selected" : ""}`;
      btn.setAttribute("aria-selected", String(sel));
      btn.dataset.model = m;
      const lbl = document.createElement("span");
      lbl.textContent = m;
      btn.append(lbl);
      if (sel) btn.append(makeSvg("M5 12.5 10 17.5 19.5 7"));
      frag.append(btn);
    }
    el.modelMenu.replaceChildren(frag);
  }

  function closeModelMenu() {
    el.modelMenu.hidden = true;
    el.modelBtn.setAttribute("aria-expanded", "false");
  }

  function toggleModelMenu() {
    if (requestController) return;
    const opening = el.modelMenu.hidden;
    if (opening) renderModelMenu();
    el.modelMenu.hidden = !opening;
    el.modelBtn.setAttribute("aria-expanded", String(opening));
  }

  // ---- API Key Modal ----
  function openKeyModal() {
    closeModelMenu();
    closeMobileSidebar();
    const exists = hasApiKey();
    el.keyInput.value = "";
    el.keyInput.type = "password";
    el.keyInput.placeholder = exists ? "Enter new key to replace saved key..." : "csk-...";
    el.keyPeek.classList.remove("active");
    el.keyRemove.hidden = !exists;
    el.keyModal.hidden = false;
    el.keyInput.focus();
  }

  function closeKeyModal() {
    if (el.keyModal.hidden) return;
    el.keyInput.value = "";
    el.keyModal.hidden = true;
    el.prompt.focus();
  }

  // ---- Message Cards ----
  function appendMessage(message, targetContainer = el.messages) {
    const isUser = message.role === "user";
    const article = document.createElement("article");
    article.className = `message ${isUser ? "user" : "assistant"}${message.pending ? " pending" : ""}`;

    const header = document.createElement("div");
    header.className = "message-header";

    const role = document.createElement("p");
    role.className = "message-role";
    role.textContent = isUser ? "YOU" : "DKCHATEBRAS";

    const copyBtn = document.createElement("button");
    copyBtn.type = "button";
    copyBtn.className = "copy-btn";
    copyBtn.setAttribute("aria-label", "Copy message");
    copyBtn.title = "Copy message";
    const copyPath = "M9 9h10v11H9zM5 15H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v1";
    const checkPath = "M5 12.5 10 17.5 19.5 7";
    copyBtn.append(makeSvg(copyPath));
    let copyTimer = 0;
    copyBtn.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(message.content || "");
        window.clearTimeout(copyTimer);
        copyBtn.classList.add("copied");
        copyBtn.replaceChildren(makeSvg(checkPath));
        showToast("Copied message to clipboard");
        copyTimer = window.setTimeout(() => {
          copyBtn.classList.remove("copied");
          copyBtn.replaceChildren(makeSvg(copyPath));
        }, 1800);
      } catch {
        showToast("Clipboard access unavailable");
      }
    });

    header.append(role, copyBtn);

    const body = document.createElement("div");
    body.className = "message-body";
    body.textContent = message.content;
    if (!message.pending && message.content) {
      renderMarkdown(body, message.content);
    }

    article.append(header, body);
    targetContainer.append(article);
    return { article, body };
  }

  function renderChat() {
    const hasMessages = Boolean(activeChat?.messages.length);
    el.emptyState.hidden = hasMessages;
    el.messages.classList.toggle("visible", hasMessages);
    el.messages.replaceChildren();

    if (hasMessages) {
      const frag = document.createDocumentFragment();
      for (const msg of activeChat.messages) appendMessage(msg, frag);
      el.messages.append(frag);
      requestAnimationFrame(scrollToBottom);
    }
    updateStatusIndicators();
  }

  // ---- Chat Actions ----
  function cancelCurrentRequest() {
    if (!requestController) return;
    requestController.abort();
    requestController = null;
    setStreaming(false);
  }

  function startNewChat() {
    if (requestController) {
      showToast("Stop the current response before starting a new chat");
      return;
    }
    activeLoadId += 1;
    activeChat = createChat();
    renderChat();
    renderHistory();
    closeMobileSidebar();
    closeModelMenu();
    el.prompt.focus();
  }

  async function selectChat(id) {
    if (activeChat?.id === id) {
      closeMobileSidebar();
      return;
    }
    if (requestController) {
      showToast("Stop the current response before switching chats");
      return;
    }
    const loadId = ++activeLoadId;
    closeMobileSidebar();

    try {
      const chat = await readChat(id);
      if (loadId !== activeLoadId) return;
      if (!chat) {
        summaries = summaries.filter((item) => item.id !== id);
        renderHistory();
        showToast("That conversation is no longer available.");
        return;
      }
      activeChat = chat;
      if (chat.model && MODELS.includes(chat.model)) activeModel = chat.model;
      renderChat();
      renderHistory();
    } catch (err) {
      showToast(`Could not load conversation: ${err.message}`);
    }
  }

  async function deleteChat(id) {
    if (requestController) return;
    deletedChatIds.add(id);
    try {
      await removeStoredChat(id);
      summaries = summaries.filter((item) => item.id !== id);
      if (activeChat?.id === id) {
        activeChat = createChat();
        renderChat();
      }
      renderHistory();
      updateStatusIndicators();
      showToast("Chat deleted");
    } catch (err) {
      deletedChatIds.delete(id);
      showToast(`Could not delete chat: ${err.message}`);
    }
  }

  function resizePrompt() {
    el.prompt.style.height = "auto";
    el.prompt.style.height = `${Math.min(el.prompt.scrollHeight, 128)}px`;
    el.send.disabled = !el.prompt.value.trim() && !requestController;
  }

  function setStreaming(isStreaming) {
    el.send.classList.toggle("streaming", isStreaming);
    el.send.disabled = !isStreaming && !el.prompt.value.trim();
    el.send.setAttribute("aria-label", isStreaming ? "Stop response" : "Send message");
    el.modelBtn.disabled = isStreaming;
    el.composer.classList.toggle("disabled", isStreaming);
    el.prompt.disabled = isStreaming;
    el.prompt.placeholder = isStreaming
      ? "Streaming response... (Esc to stop)"
      : "Message DKChatebras... (Enter to send, Shift+Enter for newline)";
    updateStatusIndicators();
  }

  function parseStreamLine(line, onText) {
    if (!line.startsWith("data:")) return false;
    const data = line.slice(5).trim();
    if (!data || data === "[DONE]") return data === "[DONE]";
    try {
      const ev = JSON.parse(data);
      const content = ev.choices?.[0]?.delta?.content;
      if (typeof content === "string") onText(content);
    } catch {}
    return false;
  }

  async function streamCompletion(messages, model, signal, onText) {
    const apiKey = getApiKey();
    const res = await fetch(config.apiUrl || "https://api.cerebras.ai/v1/chat/completions", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ model, messages, stream: true }),
      signal,
    });

    if (!res.ok) {
      const raw = await res.text();
      let detail = raw;
      try {
        const parsed = JSON.parse(raw);
        detail = parsed.error?.message || parsed.message || raw;
      } catch {}
      throw new Error(detail || `Cerebras returned HTTP ${res.status}`);
    }
    if (!res.body) throw new Error("This browser does not support streamed responses.");

    const reader = res.body.getReader();
    const decoder = new TextDecoder();
    let buffer = "";
    let doneEvent = false;
    try {
      while (!doneEvent) {
        const { value, done } = await reader.read();
        if (done) break;
        buffer += decoder.decode(value, { stream: true });
        const lines = buffer.split(/\r?\n/);
        buffer = lines.pop() || "";
        for (const line of lines) {
          if (parseStreamLine(line, onText)) {
            doneEvent = true;
            break;
          }
        }
      }
      buffer += decoder.decode();
      if (buffer) parseStreamLine(buffer, onText);
    } finally {
      reader.cancel().catch(() => {});
      reader.releaseLock();
    }
  }

  async function sendMessage(text) {
    if (requestController) return;
    if (!hasApiKey()) {
      pendingPromptAfterKey = text;
      openKeyModal();
      showToast("Add your Cerebras API key, then send again");
      return;
    }

    if (!activeChat) activeChat = createChat();
    const chat = activeChat;
    const isFirst = chat.messages.length === 0;
    const userMsg = { role: "user", content: text };
    chat.model = activeModel;
    chat.messages.push(userMsg);
    chat.updatedAt = Date.now();
    if (isFirst) chat.title = titleFrom(text);

    el.emptyState.hidden = true;
    el.messages.classList.add("visible");
    appendMessage(userMsg);
    updateSummary(chat);
    persistChat(chat).catch((err) => showToast(`History could not be saved: ${err.message}`));

    const assistantMsg = { role: "assistant", content: "", pending: true };
    chat.messages.push(assistantMsg);
    const assistantView = appendMessage(assistantMsg);
    scrollToBottom();

    el.prompt.value = "";
    el.prompt.style.height = "auto";
    requestController = new AbortController();
    const controller = requestController;
    setStreaming(true);

    let streamDisplay = "";
    let paintFrame = null;
    const paint = () => {
      paintFrame = null;
      const shouldFollow = activeChat === chat && isNearBottom();
      assistantView.body.classList.remove("markdown");
      assistantView.body.textContent = streamDisplay;
      if (shouldFollow) scrollToBottom();
    };
    const schedulePaint = () => {
      if (paintFrame === null) paintFrame = requestAnimationFrame(paint);
    };
    const flushPaint = () => {
      if (paintFrame === null) return;
      cancelAnimationFrame(paintFrame);
      paint();
    };

    try {
      const reqMsgs = chat.messages.slice(0, -1).map(({ role, content }) => ({ role, content }));
      await streamCompletion(reqMsgs, activeModel, controller.signal, (chunk) => {
        assistantMsg.content += chunk;
        streamDisplay += filterStreamChunk(chunk);
        schedulePaint();
      });
      if (!assistantMsg.content) assistantMsg.content = "Cerebras returned an empty response.";
    } catch (err) {
      if (err.name === "AbortError") {
        if (!assistantMsg.content) assistantMsg.content = "Generation stopped.";
      } else {
        showToast(err.message || "Request failed");
        if (!assistantMsg.content) assistantMsg.content = err.message || "Request failed.";
      }
    } finally {
      flushPaint();
      assistantMsg.pending = false;
      assistantView.article.classList.remove("pending");
      if (assistantMsg.content) renderMarkdown(assistantView.body, assistantMsg.content);
      chat.updatedAt = Date.now();
      if (requestController === controller) {
        requestController = null;
        setStreaming(false);
        el.prompt.focus();
      }
      if (!deletedChatIds.has(chat.id)) {
        updateSummary(chat);
        persistChat(chat).catch((err) => showToast(`History could not be saved: ${err.message}`));
      }
    }
  }

  // ---- Event Listeners ----
  el.composer.addEventListener("submit", (e) => {
    e.preventDefault();
    if (requestController) {
      requestController.abort();
      return;
    }
    const text = el.prompt.value.trim();
    if (text) sendMessage(text);
  });

  el.prompt.addEventListener("input", resizePrompt);
  el.prompt.addEventListener("keydown", (e) => {
    if (e.key === "Enter" && !e.shiftKey && !e.isComposing) {
      e.preventDefault();
      el.composer.requestSubmit();
    }
  });

  el.historyList.addEventListener("click", (e) => {
    const del = e.target.closest("[data-delete-id]");
    if (del) { deleteChat(del.dataset.deleteId); return; }
    const item = e.target.closest("[data-chat-id]");
    if (item) selectChat(item.dataset.chatId);
  });

  el.suggestions.addEventListener("click", (e) => {
    const btn = e.target.closest("[data-prompt]");
    if (btn) sendMessage(btn.dataset.prompt);
  });

  el.newChat.addEventListener("click", startNewChat);
  el.brandHome.addEventListener("click", (e) => { e.preventDefault(); startNewChat(); });
  el.toggleSidebar.addEventListener("click", toggleSidebar);
  el.sidebarScrim.addEventListener("click", closeMobileSidebar);
  el.sidebarFooter.addEventListener("click", openKeyModal);
  el.keyBtn.addEventListener("click", openKeyModal);
  el.deleteCurrent.addEventListener("click", () => {
    if (activeChat && activeChat.messages.length && !requestController) deleteChat(activeChat.id);
  });

  el.modelBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    toggleModelMenu();
  });
  el.modelMenu.addEventListener("click", (e) => {
    const opt = e.target.closest("[data-model]");
    if (!opt) return;
    activeModel = opt.dataset.model;
    if (activeChat && !requestController) {
      activeChat.model = activeModel;
      if (activeChat.messages.length) persistChat(activeChat).catch(() => {});
    }
    closeModelMenu();
    updateStatusIndicators();
  });
  document.addEventListener("click", (e) => {
    if (!el.modelMenu.hidden && !e.target.closest(".model-wrap")) closeModelMenu();
  });

  // API Key modal events
  el.keyModal.addEventListener("click", (e) => {
    if (e.target === el.keyModal) closeKeyModal();
  });
  el.keyCancel.addEventListener("click", closeKeyModal);
  el.keyPeek.addEventListener("click", () => {
    const showing = el.keyInput.type === "text";
    el.keyInput.type = showing ? "password" : "text";
    el.keyPeek.classList.toggle("active", !showing);
    el.keyInput.focus();
  });
  el.keyRemove.addEventListener("click", () => {
    try {
      removeApiKey();
      closeKeyModal();
      updateStatusIndicators();
      showToast("API key removed");
    } catch (err) {
      showToast(`Could not remove key: ${err.message}`);
    }
  });
  el.keyForm.addEventListener("submit", (e) => {
    e.preventDefault();
    const val = el.keyInput.value.trim();
    if (!val) {
      showToast("Enter an API key first");
      return;
    }
    try {
      storeApiKey(val);
      closeKeyModal();
      updateStatusIndicators();
      showToast("API key saved locally");
      if (pendingPromptAfterKey) {
        const p = pendingPromptAfterKey;
        pendingPromptAfterKey = "";
        sendMessage(p);
      }
    } catch (err) {
      showToast(`API key could not be saved: ${err.message}`);
    }
  });

  // Keyboard shortcuts (exact parity with Windows & Linux!)
  document.addEventListener("keydown", (e) => {
    const mod = e.ctrlKey || e.metaKey;
    if (e.key === "Escape") {
      if (!el.keyModal.hidden) { closeKeyModal(); return; }
      if (!el.modelMenu.hidden) { closeModelMenu(); return; }
      if (requestController) { requestController.abort(); return; }
      closeMobileSidebar();
      return;
    }
    if (!el.keyModal.hidden) return;
    if (mod && e.key.toLowerCase() === "n") { e.preventDefault(); startNewChat(); return; }
    if (mod && e.key.toLowerCase() === "b") { e.preventDefault(); toggleSidebar(); return; }
    if (mod && e.key.toLowerCase() === "k") { e.preventDefault(); openKeyModal(); }
  });

  window.addEventListener("beforeunload", () => {
    cancelCurrentRequest();
    window.clearTimeout(toastTimer);
    if (wasmExports) wasmExports.dk_reset();
  });

  // ---- Init ----
  async function initialize() {
    migrateConfiguredApiKey();
    const preferred = config.defaultModel || MODELS[0];
    if (MODELS.includes(preferred)) activeModel = preferred;
    activeChat = createChat();
    resizePrompt();
    updateStatusIndicators();

    // Warm up Zig Wasm engine asynchronously without blocking first paint
    loadWasmEngine().catch(() => {});

    try {
      summaries = await readSummaries();
    } catch (err) {
      showToast(`Local history is unavailable: ${err.message}`);
    }
    renderHistory();
  }

  initialize();
})();
