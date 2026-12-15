chrome.runtime.onInstalled.addListener(({ reason }) => {
  if (reason === "install") chrome.runtime.openOptionsPage();
});
chrome.action.onClicked.addListener(() => chrome.runtime.openOptionsPage());

// Pairing is optional. Only retain the most recent zone with a short validity window.
async function refreshMac() {
  const { macEnabled } = await chrome.storage.local.get("macEnabled");
  if (!macEnabled) return;
  try {
    const { zone } = await chrome.runtime.sendNativeMessage(
      "com.hourfold.zone",
      { action: "zone" },
    );
    if (!zone) throw Error("Mac app unavailable");
    new Intl.DateTimeFormat("en", { timeZone: zone });
    await chrome.storage.local.set({ macZone: zone, macAt: Date.now() });
  } catch {
    await chrome.storage.local.remove(["macZone", "macAt"]);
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
    await chrome.storage.local.remove(["macZone", "macAt"]);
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
