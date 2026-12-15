"use strict";
const $ = (id) => document.getElementById(id);
const device = Intl.DateTimeFormat().resolvedOptions().timeZone;
const zones = [
  ...new Set([
    ...Intl.supportedValuesOf("timeZone"),
    device,
    ...Object.keys(Hourfold.cities),
    "UTC",
  ]),
].sort();
const pretty = (z) => z.split("/").at(-1).replaceAll("_", " ");
const contacts = {};
let incoming = false;
for (const z of zones) {
  $("home").add(new Option(z.replaceAll("_", " "), z));
  for (const id of ["origin", "target"]) $(id).add(new Option(pretty(z), z));
  $("zones").append(new Option(z, z));
}
for (const city of Object.values(Hourfold.cities).flat())
  $("zones").append(new Option(city, city));
$("home").prepend(new Option("Automatic · " + pretty(device), ""));
for (const id of ["origin", "target"])
  $(id).prepend(new Option("Unknown zone", ""));
function preview() {
  const from = $("origin").value,
    to = $("target").value;
  const text = $("sample").value;
  const { edits } = Hourfold.convert(text, {
    from: from || undefined,
    to: to || undefined,
    incoming,
  });
  const out = $("result");
  out.replaceChildren();
  let cursor = 0;
  for (const edit of edits) {
    const mark = document.createElement("mark");
    mark.textContent = edit.replacement;
    out.append(text.slice(cursor, edit.start), mark);
    cursor = edit.end;
  }
  out.append(
    edits.length ? text.slice(cursor) : "No change needed or time unclear.",
  );
  const matches =
    edits[0]?.replacement.match(/\d{1,2}(?::\d\d)?(?:am|pm)/gi) || [];
  for (const [i, k, x, y] of [
    [0, "a", 116, 121],
    [1, "b", 218, 197],
  ]) {
    const known = Boolean(i ? to : from);
    for (const hand of ["h", "m"])
      $(k + hand).style.visibility = known ? "visible" : "hidden";
    if (!known) continue;
    const time =
      matches[i] ||
      new Intl.DateTimeFormat("en-GB", {
        timeZone: i ? to : from,
        hour: "2-digit",
        minute: "2-digit",
      }).format(new Date());
    const [h, m] = time.match(/\d+/g).map(Number);
    $(k + "h").setAttribute(
      "transform",
      "rotate(" + (h * 30 + (m || 0) / 2) + " " + x + " " + y + ")",
    );
    $(k + "m").setAttribute(
      "transform",
      "rotate(" + (m || 0) * 6 + " " + x + " " + y + ")",
    );
  }
}
function render() {
  $("people").replaceChildren();
  for (const [id, c] of Object.entries(contacts)) {
    const row = document.createElement("div"),
      name = document.createElement("div"),
      zone = document.createElement("small"),
      remove = document.createElement("button");
    row.className = "person";
    zone.textContent = c.zone.replaceAll("_", " ");
    name.append(id, zone);
    remove.textContent = "Remove";
    remove.onclick = async () => {
      delete contacts[id];
      await chrome.storage.local.set({ contacts });
      render();
      $("feedback").textContent = "Contact removed.";
    };
    row.append(name, remove);
    $("people").append(row);
  }
}
$("add").onsubmit = async (event) => {
  event.preventDefault();
  const id = Hourfold.key($("id").value);
  const value = $("zone").value.trim();
  const zone =
    Hourfold.cityZone(value) ||
    zones.find((z) =>
      [z.toLowerCase(), pretty(z).toLowerCase()].includes(value.toLowerCase()),
    );
  if (!/^(?:[^@\s]+@[^@\s]+\.[^@\s]+|\+\d{8,15})$/.test(id))
    return ($("feedback").textContent =
      "Enter an email address or a phone number with country code.");
  if (!zone)
    return ($("feedback").textContent = "Choose a time zone from the list.");
  contacts[id] = { zone };
  await chrome.storage.local.set({ contacts });
  $("feedback").textContent = "Saved on this device.";
  $("add").reset();
  render();
  $("origin").value = $("home").value || device;
  $("target").value = zone;
  preview();
};
for (const id of ["origin", "target", "sample"]) $(id).oninput = preview;
for (const id of ["send", "read"])
  $(id).onclick = () => {
    if (incoming === (id === "read")) return;
    incoming = !incoming;
    [$("origin").value, $("target").value] = [
      $("target").value,
      $("origin").value,
    ];
    $("read").setAttribute("aria-pressed", incoming);
    $("send").setAttribute("aria-pressed", !incoming);
    preview();
  };
chrome.storage.local.get(null).then((data) => {
  Object.assign(contacts, data.contacts || {});
  render();
  $("home").value = data.home || "";
  $("origin").value = data.home || device;
  $("target").value =
    $("origin").value === "America/New_York"
      ? "America/Chicago"
      : "America/New_York";
  $("home").onchange = () => {
    chrome.storage.local.set({ home: $("home").value });
    $("origin").value = $("home").value || device;
    preview();
  };
  for (const id of ["enabled", "incoming", "outgoing", "area"]) {
    $(id).checked = data[id] !== false;
    $(id).onchange = () => {
      chrome.storage.local.set({ [id]: $(id).checked });
      $("state").textContent = $("enabled").checked ? "Active" : "Paused";
    };
  }
  $("state").textContent = $("enabled").checked ? "Active" : "Paused";
  preview();
});

async function macStatus() {
  const { macEnabled, macZone, macAt } = await chrome.storage.local.get([
    "macEnabled",
    "macZone",
    "macAt",
  ]);
  const zone =
    macEnabled && macZone && Date.now() - macAt < 300000 && Date.now() >= macAt
      ? macZone
      : "";
  $("home").options[0].textContent = "Automatic · " + pretty(zone || device);
  $("macStatus").textContent = macEnabled
    ? zone
      ? "Connected · " +
        pretty(zone) +
        ($("home").value ? " (manual override active)" : "")
      : "Waiting for the app. Using your browser time zone in Automatic mode."
    : "Optional. Recipient lookup needs separate permission on your Mac.";
  $("macConnect").textContent = macEnabled
    ? "Refresh connection"
    : "Use Mac time zone";
  $("macOff").hidden = !macEnabled;
  if (
    zone &&
    !$("home").value &&
    $("origin").value === device &&
    zones.includes(zone)
  ) {
    $("origin").value = zone;
    preview();
  }
}
chrome.runtime.getPlatformInfo().then(({ os }) => {
  if (os !== "mac") return;
  $("pairMac").hidden = false;
  $("extensionId").value = chrome.runtime.id;
  $("extensionId").onclick = () => $("extensionId").select();
  $("macConnect").onclick = async () => {
    if (
      !(await chrome.permissions.request({ permissions: ["nativeMessaging"] }))
    )
      return;
    await chrome.storage.local.set({ macEnabled: true });
    await chrome.runtime.sendMessage({ action: "configureMac" });
    macStatus();
  };
  $("macOff").onclick = async () => {
    await chrome.storage.local.set({ macEnabled: false });
    await chrome.runtime.sendMessage({ action: "configureMac" });
    await chrome.permissions.remove({ permissions: ["nativeMessaging"] });
    $("origin").value = $("home").value || device;
    preview();
    macStatus();
  };
  chrome.storage.onChanged.addListener(macStatus);
  macStatus();
});
