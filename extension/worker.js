chrome.runtime.onInstalled.addListener(({ reason }) => {
  if (reason === "install") chrome.runtime.openOptionsPage();
});
chrome.action.onClicked.addListener(() => chrome.runtime.openOptionsPage());

// Pairing is optional. Only retain the most recent zone with a short validity window.
async function refreshMac() {
  const { macEnabled } = await chrome.storage.local.get("macEnabled");
  if (!macEnabled) return;
  try {
    const { zone, contacts } = await chrome.runtime.sendNativeMessage(
      "com.hourfold.zone",
      { action: "zone" },
    );
    if (!zone) throw Error("Mac app unavailable");
    new Intl.DateTimeFormat("en", { timeZone: zone });
    await chrome.storage.local.set({
      macZone: zone,
      macAt: Date.now(),
      macContacts: contacts === true,
    });
  } catch {
    await chrome.storage.local.remove(["macZone", "macAt", "macContacts"]);
  }
}
chrome.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === "hourfold-mac") refreshMac();
});
async function configureMac() {
  const { macEnabled } = await chrome.storage.local.get("macEnabled");
  if (macEnabled) {
    await chrome.alarms.create("hourfold-mac", { periodInMinutes: 2 });
    await refreshMac();
  } else {
    await chrome.alarms.clear("hourfold-mac");
    await chrome.storage.local.remove(["macZone", "macAt", "macContacts"]);
  }
}
chrome.runtime.onStartup.addListener(configureMac);
chrome.runtime.onInstalled.addListener(configureMac);
chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (
    msg.action !== "configureMac" ||
    sender.url !== chrome.runtime.getURL("settings.html")
  )
    return;
  configureMac().then(
    () => reply(true),
    () => reply(false),
  );
  return true;
});

chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  if (
    msg.action !== "contact" ||
    sender.id !== chrome.runtime.id ||
    !sender.tab ||
    typeof msg.id !== "string" ||
    msg.id.length > 150
  )
    return;
  const origins = chrome.runtime
    .getManifest()
    .content_scripts[0].matches.map((m) => m.slice(0, -1));
  if (!origins.some((origin) => sender.url?.startsWith(origin))) return;
  (async () => {
    const prefs = await chrome.storage.local.get([
      "macEnabled",
      "macContacts",
      "enabled",
      "outgoing",
      "area",
    ]);
    if (
      !prefs.macEnabled ||
      !prefs.macContacts ||
      prefs.enabled === false ||
      prefs.outgoing === false
    )
      return {};
    const result = await chrome.runtime.sendNativeMessage("com.hourfold.zone", {
      action: "contact",
      id: msg.id,
      area: prefs.area === false ? "no" : "yes",
    });
    if (result?.zone) {
      new Intl.DateTimeFormat("en", { timeZone: result.zone });
      return { zone: result.zone };
    }
    return {};
  })().then(reply, () => reply({}));
  return true;
});
