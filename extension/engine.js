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
  // Selected geographic NPAs, grouped by typical time zone. See mac/README.md.
  const areas = {
    "America/New_York": "201 202 203 207 212 215 216 220 223 227 229 231 234 239 240 248 252 260 267 269 272 276 283 301 302 304 305 313 315 317 321 324 326 329 330 332 336 339 347 351 352 363 380 386 401 404 407 410 412 413 419 434 436 440 443 445 463 465 470 472 475 478 484 502 508 513 516 517 518 540 551 561 567 570 571 574 582 585 586 603 607 609 610 614 616 617 624 631 640 645 646 656 667 678 679 680 681 686 689 703 704 706 716 717 718 724 727 728 732 734 740 743 754 757 762 765 770 771 772 774 781 786 802 803 804 810 813 814 821 826 828 835 838 839 843 845 848 854 856 857 859 860 862 863 864 865 878 904 908 910 912 914 917 919 929 934 937 941 943 947 948 954 959 973 978 980 984 989",
    "America/Chicago": "205 210 214 217 218 219 224 225 228 235 251 254 256 262 274 281 309 312 314 316 318 319 320 325 327 331 334 337 346 353 361 402 405 409 414 417 430 447 457 464 469 471 479 483 501 504 507 512 515 531 534 539 557 563 572 573 580 601 608 612 615 618 621 629 630 636 641 651 659 660 662 682 708 712 713 715 726 730 731 737 763 769 773 779 806 815 816 817 830 832 847 861 870 872 901 903 913 918 920 924 936 938 940 945 952 956 972 975 979 985",
    "America/Denver": "303 307 385 406 435 505 575 719 720 748 801 915 970 983",
    "America/Phoenix": "480 520 602 623",
    "America/Los_Angeles": "206 209 213 253 279 310 323 341 350 357 360 369 408 415 424 425 442 503 509 510 530 559 562 564 619 626 628 650 657 661 669 702 707 714 725 738 747 760 805 818 820 831 837 840 858 909 916 925 949 951 971",
    "America/Toronto": "416 437 438 514 613 647",
    "America/Vancouver": "604 778",
    "America/Puerto_Rico": "787 939",
    "Pacific/Honolulu": "808",
  };
  // Contacts and Messages may insert non-breaking hyphens and bidi marks.
  const cleanPhone = (s) => s.normalize("NFKC")
    .replace(/[\u200b-\u200f\u202a-\u202e\u2066-\u2069]/g, "")
    .replace(/[\u2010-\u2015\u2212]/g, "-")
    .replace(/^tel:/i, "").trim();
  const phone = (s) =>
    /^\+?[\d\s().-]+$/.test(s.trim()) && s.replace(/\D/g, "").length >= 8;
  function key(s = "") {
    const cleaned = cleanPhone(s);
    if (!phone(cleaned)) return s.toLowerCase().trim();
    s = cleaned;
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

  // A number on its own may be a count. Look for a scheduling question or
  // a day and a clock cue, including the short replies used in Messages.
  function schedulingTime(prefix, tail, hasMinutes) {
    const left = prefix.trim().toLowerCase();
    const right = tail.trim().toLowerCase().replace(/[?!.]+$/, "").trim();
    const day = /^(?:on\s+)?(?:today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)$/;
    const dayBefore = /\b(?:today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)(?:,?\s+(?:at|around|by))?$/;
    const call = /\b(?:call|meet|meeting|chat|talk|sync|appointment|available|free|ring|facetime|connect|catch up|zoom|video chat|phone|conference|interview|hang out|starts?|ends?)\b/;
    const clockCue = /\b(?:at|around|by|about|until|after|before)$/;
    const proposal = /\b(?:(?:how|what) about|(?:can|could|shall) we (?:do|try)|let['’]?s (?:do|try)|does|would|is)$/;
    const works = /^(?:work(?:s)?|sound(?:s)? (?:good|ok|okay)|(?:be )?(?:good|ok|okay|fine|better))(?: (?:for|with|to) (?:me|us|you|everyone|you all))?(?: (?:on )?(?:today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday))?$/;
    if (/\b(?:quantity|price|budget|cost|score|ratio|verse|chapter|page|version|option|table|size|order|room|level|ticket|party of|group of|number|bus|route|train|under|over)\b/i.test(left))
      return false;
    if (works.test(right))
      return !left || proposal.test(left) || dayBefore.test(left) || clockCue.test(left);
    if (right && !day.test(right)) return false;
    if (dayBefore.test(left) && (clockCue.test(left) || hasMinutes || call.test(left))) return true;
    if (call.test(left) && clockCue.test(left)) return true;
    if (day.test(right) && (proposal.test(left) || clockCue.test(left) || !left)) return true;
    if (hasMinutes && (!left || /\b(?:how about|what about|can we do|let['’]?s do|at|around|by)$/.test(left))) return true;
    return /\b(?:how|what) about$/.test(left) && /\?\s*$/.test(tail);
  }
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
      const scheduled = !mer && !zoneToken && !incoming &&
        schedulingTime(prefix, tail, !!min);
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
        !scheduled &&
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
        !scheduled &&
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
        if (!am && !pm && scheduled) {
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
              // Never guess AM/PM. Display both clocks only when both
              // interpretations agree on the day, half-day and clock change.
              let label = senderLabel(source, a);
              if (to) {
                const morning = parts(a, to), evening = parts(b, to);
                if (dateOf(morning) !== date || dateOf(evening) !== date ||
                    morning.hour >= 12 || evening.hour !== morning.hour + 12 ||
                    morning.minute !== evening.minute ||
                    (morning.hour === h % 12 && morning.minute === Number(min || 0)))
                  continue;
                label = clock(morning.hour, morning.minute).slice(0, -2) + " your time";
              }
              edits.push({
                start: m.index,
                end: m.index + raw.length,
                raw,
                label,
                replacement: to ? raw + " my time (" + label + ")" : raw + " " + label,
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
