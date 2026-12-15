// Shared by the extension, local preview, and Node tests. No browser permissions.
(() => {
  "use strict";
  const cities = {
    "America/New_York": [
      "new york",
      "nyc",
      "boston",
      "miami",
      "atlanta",
      "philadelphia",
      "washington dc",
      "brooklyn",
      "manhattan",
      "new york city",
      "orlando",
    ],
    "America/Chicago": [
      "chicago",
      "austin",
      "houston",
      "dallas",
      "minneapolis",
      "nashville",
      "new orleans",
    ],
    "America/Los_Angeles": [
      "los angeles",
      "san francisco",
      "seattle",
      "las vegas",
      "san diego",
      "portland or",
      "san jose",
      "oakland",
    ],
    "America/Denver": ["denver", "salt lake city", "boulder"],
    "America/Phoenix": ["phoenix", "tucson"],
    "America/Toronto": ["toronto", "ottawa", "montreal"],
    "America/Vancouver": ["vancouver"],
    "Pacific/Honolulu": ["honolulu"],
    "Europe/London": ["london", "manchester", "edinburgh"],
    "Europe/Paris": ["paris", "lyon"],
    "Europe/Berlin": ["berlin", "munich"],
    "Europe/Dublin": ["dublin"],
    "Europe/Madrid": ["madrid", "barcelona"],
    "Europe/Amsterdam": ["amsterdam"],
    "Asia/Tokyo": ["tokyo"],
    "Asia/Kolkata": ["delhi", "new delhi", "mumbai", "bengaluru", "bangalore"],
    "Asia/Singapore": ["singapore"],
    "Asia/Dubai": ["dubai"],
    "Australia/Sydney": ["sydney"],
    "Australia/Melbourne": ["melbourne"],
    "Pacific/Auckland": ["auckland"],
  };
  // Deliberately limited to selected North American numbering areas.
  const areas = {
    "America/New_York":
      "212 332 347 646 718 917 929 516 914 617 857 305 786 404 678 770 202 215 267 407 813 954 201 973 704 919",
    "America/Chicago":
      "312 773 872 630 847 708 512 737 214 469 972 713 281 832 612 651 615 504 314 414",
    "America/Denver": "303 720 970 801 385 719",
    "America/Phoenix": "480 602 623 520",
    "America/Los_Angeles":
      "206 425 253 415 628 650 408 669 510 213 310 424 323 818 747 619 858 702 725 503",
    "America/Toronto": "416 647 437 514 438 613",
    "America/Vancouver": "604 778",
  };
  const phone = (s) =>
    /^\+?[\d\s().-]+$/.test(s.trim()) && s.replace(/\D/g, "").length >= 8;
  function key(s = "") {
    if (!phone(s)) return s.toLowerCase().trim();
    const n = s.replace(/\D/g, "");
    return "+" + (n.length === 10 && !s.trim().startsWith("+") ? "1" : "") + n;
  }
  function cityZone(s = "") {
    const city = s.split(",")[0].trim().toLowerCase().replace(/\./g, "");
    return Object.keys(cities).find((z) => cities[z].includes(city));
  }
  function resolve(id, contacts = {}, location = "", useArea = true) {
    const k = key(id);
    const saved = Object.hasOwn(contacts, k) && contacts[k];
    if (saved?.zone) return { zone: saved.zone, source: "saved" };
    const city = cityZone(location);
    if (city) return { zone: city, source: "city" };
    if (useArea && /^\+1\d{10}$/.test(k)) {
      const zone = Object.keys(areas).find((z) =>
        areas[z].split(" ").includes(k.slice(2, 5)),
      );
      if (zone) return { zone, source: "area" };
    }
    return null;
  }
  const formats = new Map();
  function parts(ms, zone) {
    if (!formats.has(zone))
      formats.set(
        zone,
        new Intl.DateTimeFormat("en-GB", {
          timeZone: zone,
          year: "numeric",
          month: "2-digit",
          day: "2-digit",
          hour: "2-digit",
          minute: "2-digit",
          hourCycle: "h23",
        }),
      );
    return Object.fromEntries(
      formats
        .get(zone)
        .formatToParts(ms)
        .filter((p) => p.type !== "literal")
        .map((p) => [p.type, Number(p.value)]),
    );
  }
  const day = 86400000;
  const dateOf = (p) => Date.UTC(p.year, p.month - 1, p.day);
  const wall = (p) => dateOf(p) + (p.hour * 60 + p.minute) * 60000;
  // Round-trip both sides of an offset transition. Reject skipped and repeated wall times.
  function instant(local, zone) {
    const candidates = new Set();
    for (const probe of [local - day, local, local + day]) {
      const ms = local - (wall(parts(probe, zone)) - probe);
      if (wall(parts(ms, zone)) === local) candidates.add(ms);
    }
    return candidates.size === 1 ? [...candidates][0] : null;
  }
  const weekdays = [
    "sunday",
    "monday",
    "tuesday",
    "wednesday",
    "thursday",
    "friday",
    "saturday",
  ];
  function dateFor(text, today) {
    if (
      /\b(?:next|last|this coming)\s+(?:week|sun|mon|tue|wed|thu|fri|sat)|\b(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may\s+\d+|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?|mon|tue|wed|thu|fri|sat|sun)\b|\d[/-]\d|\b(?:yesterday|weekend|tonight and tomorrow|day after tomorrow|\d+(?:st|nd|rd|th))\b/i.test(
        text,
      )
    )
      return null;
    const dates =
      text
        .toLowerCase()
        .match(
          /\b(?:today|tomorrow|tonight|sunday|monday|tuesday|wednesday|thursday|friday|saturday)\b/g,
        ) || [];
    if (dates.length > 1) return null;
    const weekday = weekdays.indexOf(dates[0]);
    const delta =
      weekday >= 0
        ? (weekday - new Date(today).getUTCDay() + 7) % 7
        : Number(dates[0] === "tomorrow");
    return today + delta * day;
  }
  const named = {
    ET: "America/New_York",
    CT: "America/Chicago",
    MT: "America/Denver",
    PT: "America/Los_Angeles",
    UTC: "UTC",
    GMT: "UTC",
    EST: -5,
    EDT: -4,
    CST: -6,
    CDT: -5,
    MST: -7,
    MDT: -6,
    PST: -8,
    PDT: -7,
  };
  const clock = (h, m) =>
    (h % 12 || 12) +
    (m ? ":" + String(m).padStart(2, "0") : "") +
    (h < 12 ? "am" : "pm");
  // Use regional names where the English label is unambiguous in context.
  // Elsewhere use the event's UTC offset, including fractional offsets and DST.
  function senderLabel(zone, ms) {
    const names = {
      "America/Chicago": "Central time",
      "America/Winnipeg": "Central time",
      "America/New_York": "Eastern time",
      "America/Toronto": "Eastern time",
      "America/Detroit": "Eastern time",
      "America/Denver": "Mountain time",
      "America/Edmonton": "Mountain time",
      "America/Los_Angeles": "Pacific time",
    };
    if (Object.hasOwn(names, zone)) return names[zone];
    const mins = Math.round((wall(parts(ms, zone)) - ms) / 60000);
    if (!mins) return "UTC";
    const magnitude = Math.abs(mins);
    return (
      "UTC" +
      (mins < 0 ? "-" : "+") +
      String(Math.floor(magnitude / 60)).padStart(2, "0") +
      ":" +
      String(magnitude % 60).padStart(2, "0")
    );
  }
  function convert(
    text,
    { from, to, now = Date.now(), incoming = false } = {},
  ) {
    const edits = [];
    const unchanged = { text, edits };
    if (
      (!to && (incoming || !from)) ||
      text.length > 12000 ||
      /\b(?:my time|your time|local time|their time|our time|time zone|eastern|central|pacific|mountain|london time|noon|midnight)\b|https?:\/\/|\d\s*[-–—]\s*\d/i.test(
        text,
      )
    )
      return unchanged;
    // Avoid partial edits to ranges, travel plans, offsets and third-party locations.
    if (
      /\d(?::\d\d)?\s*(?:[ap]\.?m\.?)?\s*(?:to|through|[-–—])\s*\d|\b(?:UTC|GMT)\s*[+-]|\b\d{1,2}(?::\d\d)?\s*(?:am|pm)?\s+in\s+[A-Z][a-z]+/.test(
        text,
      ) ||
      /\b(?:flight|depart|arrive|arrival|duration|elapsed|score|pace|ran)\b/i.test(
        text,
      )
    )
      return unchanged;
    const times = [
      ...text.matchAll(
        /(?<![\w.:/+\-])([01]?\d|2[0-3])(?::([0-5]\d))?(?:\s*([ap])\.?m\.?(?!\w))?(?:[ \t]+([A-Z]{2,5})\b)?(?![\w:]|\.\d)/gi,
      ),
    ];
    for (const m of times) {
      let [, h, min, mer, word] = m;
      const prefix = text.slice(0, m.index);
      const zoneToken =
        word && Object.hasOwn(named, word.toUpperCase())
          ? word.toUpperCase()
          : null;
      if (
        word &&
        !zoneToken &&
        (/^[A-Z]{2,5}$/.test(word) ||
          /^(?:ist|bst|cet|cest|aest|jst|gmt|utc)$/i.test(word))
      )
        continue;
      let raw =
        word && !zoneToken ? m[0].slice(0, -word.length).trimEnd() : m[0];
      if (!/m\.\s+[a-z]/.test(text.slice(m.index)))
        raw = raw.replace(/\.$/, "");
      const tail = text.slice(m.index + raw.length);
      if (
        /^\s*(?:[-–—+]|(?:to|through|or)\s+\d|(?:minutes?|mins?|hours?|days?|weeks?|people|dollars?|%|seconds?|out of|o'clock)\b|\([A-Z]{2,5}\))/i.test(
          tail,
        ) ||
        /\d\s*(?:to|through|or|[-–—])\s*$/i.test(prefix)
      )
        continue;
      if (!incoming && zoneToken) continue;
      const source = zoneToken ? named[zoneToken] : from;
      if (source == null || source === "" || source === to) continue;
      h = Number(h);
      if (mer && (h < 1 || h > 12)) continue;
      if (
        !mer &&
        !min &&
        (h === 0 ||
          h > 12 ||
          /^\s*(?:tickets?|guests?|chairs?|seats?|items?|copies|miles?|km|years?|months?|units?)\b/i.test(
            tail,
          ))
      )
        continue;
      if (
        !mer &&
        min &&
        !/\b(at|by|around|for|until|call|meet|meeting|chat|talk|sync|start|ends?|book|free|available|schedule|appointment|tomorrow|tonight|today|lunch|dinner|breakfast)\b/i.test(
          text,
        ) &&
        !zoneToken &&
        text.trim() !== raw
      )
        continue;
      if (
        !mer &&
        !min &&
        !/\b(?:at|by|around|for|until|tomorrow|tonight|today|call|meet)\s*$/i.test(
          prefix,
        )
      )
        continue;
      if (!mer && h > 0 && h <= 12 && !/^0\d/.test(m[1])) {
        const am = /\b(?:morning|breakfast|before lunch|sunrise)\b/i.test(text);
        const pm =
          /\b(?:tonight|evening|afternoon|dinner|after work|after lunch|night)\b/i.test(
            text,
          );
        if (
          !am &&
          !pm &&
          !to &&
          !incoming &&
          /\b(?:call|meet|chat|talk|sync|appointment|available|free)\b/i.test(
            text,
          ) &&
          /\b(?:at|around|by)\s*$/i.test(prefix) &&
          /^(?:\s+(?:tomorrow|today|monday|tuesday|wednesday|thursday|friday|saturday|sunday))?\s*[?!.]?\s*$/i.test(
            tail,
          )
        ) {
          const date = dateFor(text, dateOf(parts(now, source)));
          if (date !== null) {
            const a = instant(
              date + ((h % 12) * 60 + Number(min || 0)) * 60000,
              source,
            );
            const b = instant(
              date + (((h % 12) + 12) * 60 + Number(min || 0)) * 60000,
              source,
            );
            if (
              a !== null &&
              b !== null &&
              senderLabel(source, a) === senderLabel(source, b)
            ) {
              const label = senderLabel(source, a);
              edits.push({
                start: m.index,
                end: m.index + raw.length,
                raw,
                label,
                replacement: raw + " " + label,
              });
            }
          }
          continue;
        }
        if (
          am === pm ||
          (am && h === 12) ||
          (pm && h === 12 && /\b(?:night|tonight)\b/i.test(text))
        )
          continue;
        mer = am ? "a" : "p";
      }
      if (mer) h = (h % 12) + (/p/i.test(mer) ? 12 : 0);
      const fixed = typeof source === "number";
      const today = fixed
        ? Math.floor((now + source * 3600000) / day) * day
        : dateOf(parts(now, source));
      const date = dateFor(text, today);
      if (date === null) continue;
      const local = date + (h * 60 + Number(min || 0)) * 60000;
      const ms = fixed ? local - source * 3600000 : instant(local, source);
      if (ms === null) continue;
      if (!to) {
        const label = senderLabel(source, ms);
        edits.push({
          start: m.index,
          end: m.index + raw.length,
          raw,
          label,
          replacement: clock(h, Number(min || 0)) + " " + label,
        });
        continue;
      }
      const target = parts(ms, to);
      if (wall(target) === local) continue;
      const shift = (dateOf(target) - date) / day;
      const label =
        clock(target.hour, target.minute) +
        " your time" +
        (shift
          ? ", " +
            new Intl.DateTimeFormat("en-US", {
              timeZone: to,
              weekday: "short",
              month: "short",
              day: "numeric",
            }).format(ms)
          : "");
      const replacement = incoming
        ? raw + " (" + label + ")"
        : clock(h, Number(min || 0)) + " my time (" + label + ")";
      edits.push({
        start: m.index,
        end: m.index + raw.length,
        raw,
        label,
        replacement,
      });
    }
    for (const e of [...edits].reverse())
      text = text.slice(0, e.start) + e.replacement + text.slice(e.end);
    return { text, edits };
  }
  globalThis.Hourfold = { convert, resolve, key, cityZone, cities };
})();
