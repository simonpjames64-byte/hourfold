(() => {
  "use strict";
  const { key, resolve, convert } = Hourfold;
  const gmail = location.hostname === "mail.google.com";
  const editorSelector = gmail
    ? '[contenteditable="true"][role="textbox"][g_editable="true"], [contenteditable="true"][aria-label="Message Body"]'
    : '#main footer [contenteditable="true"][role="textbox"]';
  const ignored =
    "blockquote, .gmail_quote, .gmail_signature, .gmail_extra, [data-smartmail], [contenteditable=false], a, pre, code, [hidden]";
  const composeRoot = (el) =>
    el?.closest('.M9, [role="dialog"], .ip, form') || null;
  let config,
    writing = false,
    timer;
  const device = () =>
    config.home ||
    (config.macEnabled &&
    config.macZone &&
    Date.now() - config.macAt < 300000 &&
    Date.now() >= config.macAt
      ? config.macZone
      : Intl.DateTimeFormat().resolvedOptions().timeZone);
  function lookup(node, id) {
    const location =
      node?.getAttribute("data-location") ||
      node?.getAttribute("data-profile-location") ||
      "";
    return resolve(id, config.contacts, location, config.area !== false)?.zone;
  }
  function recipient(editor) {
    if (!gmail) {
      const header = document.querySelector("#main header");
      if (
        !header ||
        header.querySelector('[data-icon*="group"]') ||
        /\bparticipants\b/i.test(header.innerText)
      )
        return;
      const name = header.querySelector(
        '[data-testid="conversation-info-header-chat-title"],span[title]',
      );
      if (!name) return;
      const id = name.getAttribute("title") || name.textContent;
      if (!/^\+?[\d\s().-]{8,}$/.test(id.trim())) return;
      return lookup(name, id);
    }
    const root = composeRoot(editor);
    if (!root) return;
    const chips = [
      ...root.querySelectorAll(
        '[data-hovercard-id*="@"], .vR [email], input[type="hidden"][name="to"], input[type="hidden"][name="cc"], input[type="hidden"][name="bcc"], [data-email*="@"]',
      ),
    ].filter((n) => !editor.contains(n) && !n.closest(".gmail_quote,.a3s"));
    const ids = new Map();
    for (const chip of chips) {
      const value =
        chip.dataset.hovercardId ||
        chip.dataset.email ||
        chip.getAttribute("email") ||
        chip.value;
      const addresses = value?.match(/[^\s<>,;"]+@[^\s<>,;"]+/g) || [];
      for (const id of addresses) ids.set(key(id), chip);
    }
    if (ids.size !== 1) return;
    const [[id, node]] = ids;
    return lookup(node, id);
  }
  function nodes(root) {
    const walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    const result = [];
    while (walk.nextNode()) {
      const n = walk.currentNode;
      if (!n.parentElement.closest(ignored) && /\d/.test(n.data))
        result.push(n);
    }
    return result;
  }
  // Keep host undo/input handling and rich formatting. Never dispatch a send.
  function outgoing(editor) {
    if (
      writing ||
      !config ||
      config.enabled === false ||
      config.outgoing === false ||
      !editor ||
      editor.innerText.length > 12000
    )
      return;
    const to = recipient(editor);
    if (!to) return;
    const from = device();
    const changes = [];
    for (const n of nodes(editor)) {
      const { edits } = convert(n.data, { from, to });
      for (const edit of edits) changes.push({ n, ...edit });
    }
    if (!changes.length) return;
    writing = true;
    try {
      editor.focus({ preventScroll: true });
      const sel = getSelection();
      for (const e of changes.reverse()) {
        if (!editor.contains(e.n) || e.n.data.slice(e.start, e.end) !== e.raw)
          continue;
        const range = document.createRange();
        range.setStart(e.n, e.start);
        range.setEnd(e.n, e.end);
        sel.removeAllRanges();
        sel.addRange(range);
        if (!document.execCommand("insertText", false, e.replacement))
          sel.collapseToEnd();
      }
    } finally {
      writing = false;
    }
  }
  document.addEventListener(
    "keydown",
    (e) => {
      if (e.isComposing || e.key !== "Enter" || e.shiftKey || e.altKey) return;
      if (gmail ? !(e.ctrlKey || e.metaKey) : e.ctrlKey || e.metaKey) return;
      outgoing(e.target.closest(editorSelector));
    },
    true,
  );
  document.addEventListener(
    "click",
    (e) => {
      const send = e.target.closest(
        gmail
          ? '[role="button"][data-tooltip^="Send ("], [role="button"][aria-label^="Send ("], [role="button"][aria-label="Send"]'
          : '#main footer [data-icon="send"], #main footer button[aria-label="Send"], #main footer button:has([data-icon="send"])',
      );
      if (!send) return;
      const root = gmail ? composeRoot(send) : document;
      const editors = root?.querySelectorAll(editorSelector);
      if (editors?.length === 1) outgoing(editors[0]);
    },
    true,
  );

  const notes = new Map();
  function clearNotes() {
    for (const note of notes.values()) note.remove();
    notes.clear();
  }
  function receivedAt(body) {
    if (gmail) {
      const stamp = body.closest(".adn")?.querySelector(".g3[title]")?.title;
      if (stamp) return Date.parse(stamp.replace(/,?\s+at\s+/i, " "));
    } else {
      const stamp = body
        .closest("[data-pre-plain-text]")
        ?.getAttribute("data-pre-plain-text");
      // Only parse unambiguous local dates in the message's displayed timestamp.
      const m = stamp
        ?.replace(/[\u200e\u200f]/g, "")
        .match(
          /\[(\d{1,2}):(\d\d)\s*([ap]m)?,\s*(\d{1,4})[\/.-](\d{1,2})[\/.-](\d{1,4})\]/i,
        );
      if (!m) return NaN;
      let [, hour, minute, mer, a, b, c] = m;
      const h = mer ? (+hour % 12) + (/p/i.test(mer) ? 12 : 0) : +hour;
      if (a.length === 4) return new Date(+a, +b - 1, +c, h, +minute).getTime();
      if (c.length !== 4 || (+a <= 12 && +b <= 12 && +a !== +b)) return NaN;
      return new Date(
        +c,
        Math.min(+a, +b) - 1,
        Math.max(+a, +b),
        h,
        +minute,
      ).getTime();
    }
    return NaN;
  }
  let scanned = new WeakMap();
  function scan() {
    if (!config || config.enabled === false || config.incoming === false)
      return;
    for (const [body, note] of notes)
      if (!body.isConnected || !note.isConnected) {
        note.remove();
        notes.delete(body);
        scanned.delete(body);
      }
    const bodies = document.querySelectorAll(
      gmail
        ? ".adn .a3s"
        : "#main .message-in .copyable-text span.selectable-text",
    );
    const to = device();
    for (const body of [...bodies].slice(-100)) {
      if (
        body.closest("[contenteditable=true]") ||
        !body.getClientRects().length
      )
        continue;
      const sender = gmail
        ? body.closest(".adn").querySelector(".gD[email]")
        : null;
      const from = gmail
        ? lookup(sender, sender?.getAttribute("email") || "")
        : recipient(body);
      const now = receivedAt(body);
      // Cache only identity, timestamp and zone metadata while a message is mounted.
      const signature = [from, to, now].join("|");
      if (scanned.get(body) === signature) continue;
      scanned.set(body, signature);
      const labels = new Set();
      for (const n of nodes(body)) {
        if (
          !Number.isFinite(now) &&
          /\b(today|tomorrow|tonight|\w+day)\b/i.test(n.data)
        )
          continue;
        const { edits } = convert(n.data, {
          incoming: true,
          from,
          to,
          now: Number.isFinite(now) ? now : Date.now(),
        });
        for (const e of edits) labels.add(e.raw + " → " + e.label);
      }
      let note = notes.get(body);
      if (!labels.size) {
        note?.remove();
        notes.delete(body);
        continue;
      }
      if (!note) {
        note = document.createElement("span");
        note.setAttribute("data-hourfold", "");
        note.style.cssText =
          "display:block; width:fit-content; margin:5px 0; padding:4px 8px; border-radius:7px; background:#dcf7ed; color:#124d44; font:500 12px/1.5 system-ui; user-select:none";
        const root = document.createElement("span");
        note.attachShadow({ mode: "closed" }).append(root);
        note._label = root;
        body.after(note);
        notes.set(body, note);
      }
      const label = [...labels].join("  ·  ");
      if (note._label.textContent !== label) {
        note._label.textContent = label;
        note.setAttribute("role", "note");
        note.setAttribute("aria-label", label);
      }
    }
  }
  function schedule() {
    if (timer) return;
    timer = setTimeout(() => {
      timer = null;
      scan();
    }, 350);
  }
  chrome.storage.local.get(null).then((data) => {
    config = data;
    scan();
    new MutationObserver((records) => {
      for (const r of records) {
        const el = r.target.nodeType === 1 ? r.target : r.target.parentElement;
        const body = el?.closest(".a3s,span.selectable-text");
        if (body) scanned.delete(body);
      }
      schedule();
    }).observe(document.body, {
      subtree: true,
      childList: true,
      characterData: true,
    });
  });
  chrome.storage.onChanged.addListener((changes, area) => {
    if (area !== "local") return;
    config ||= {};
    for (const [name, change] of Object.entries(changes))
      config[name] = change.newValue;
    scanned = new WeakMap();
    clearNotes();
    schedule();
  });
})();
