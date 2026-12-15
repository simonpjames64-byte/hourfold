# Hourfold privacy notes

Mac 0.3.0 · Chrome 0.2.0

## Chrome

Hourfold reads draft text, visible message text, sender and recipient identifiers, available profile location fields and message timestamps in matching Gmail and WhatsApp Web tabs. It uses the device time zone unless you choose another. Conversion runs in the browser. The extension has no server, analytics, external requests, cloud inference or remote code.

Chrome extension local storage holds settings, saved identifiers and time zones. Optional Mac pairing also caches the latest zone and its refresh time. Contact identifiers are stored in readable form in your browser profile. This is not a separate encrypted vault. No message history, preview text, inferred locations, or conversion log is saved by Hourfold. Contact data is shared by the matching tabs in the same browser profile, including different signed-in accounts.

The extension needs alarms for periodic updates, local storage and content script access on mail.google.com and web.whatsapp.com. It does not request access to other sites, system contacts, clipboard or browsing history. Local annotations are rendered in the host page and can be observed by that page. Outgoing conversions become part of the draft and the sent message, so the service and recipients can see them. Recipients may infer your time offset. Your email or chat provider handles drafts and messages under its own policies.

Pause with the Active switch. Remove saved contacts in People. Uninstall from Chrome to remove the extension's local settings and contacts. Removing the extension cannot recall sent text.

## Mac menu bar app

Location is off by default. With your permission, Hourfold requests approximate positions from macOS Location Services. macOS manages the underlying positioning service. Hourfold resolves them locally with the bundled map. Hourfold does not send coordinates to a geocoder, write them to disk or maintain a location history. It keeps preferences and the last selected conversion zone in user defaults. Text entered into the converter is processed in memory. Copying a result places it on your system clipboard, where clipboard history tools or Universal Clipboard may access it.

Pairing is optional. The Mac app writes the allowed extension ID and application path to ~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.hourfold.zone.json. It overwrites ~/Library/Application Support/Hourfold/current.json with the current zone and a timestamp. The helper rejects records older than 20 minutes. The file is removed on normal quit or Mac disconnection. Chrome requests only the zone using its optional native messaging permission, and falls back to browser time on connection failure or when its cached reading is over five minutes old. No message text, contacts or coordinates are sent across the bridge.

## Automatic Mac drafts

macOS Accessibility can grant broad control of other applications. Hourfold uses this permission for the frontmost supported app only, when enabled. It inspects the focused control, window title, relevant accessibility labels, draft text, recipient controls and selection. With incoming previews enabled, it can also read a focused static text item or selected read-only text. A preview may be visible in the menu bar when sharing your screen. Automatic edits become part of the normal draft and can be synced by the messaging provider.

Processing stays on this Mac. Hourfold does not log keystrokes, store conversation histories, send messages or use the clipboard for automatic edits. Brief in-memory state includes a draft fingerprint and detected contact. The Mac user defaults store settings and the contact identifiers and time zones you choose to save. They are not encrypted separately. Delete entries using **Automatic drafts → Forget a person**. Disable individual apps or pause all automation in the same menu. To revoke the broader system permission, turn off Hourfold in macOS Accessibility settings.
