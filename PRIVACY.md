# Hourfold privacy notes

Version 0.1.0

Hourfold reads draft text, visible message text, sender and recipient identifiers, available profile location fields and message timestamps in matching Gmail and WhatsApp Web tabs. It uses the device time zone unless you choose another. Conversion runs in the browser. The extension has no server, analytics, external requests, cloud inference or remote code.

The only persistent data Hourfold writes is your selected settings and saved contact identifiers with their time zones, using Chrome extension local storage. Contact identifiers are stored in readable form in your browser profile. This is not a separate encrypted vault. No message history, preview text, inferred locations, or conversion log is saved by Hourfold. Contact data is shared by the matching tabs in the same browser profile, including different signed-in accounts.

The extension needs local storage and content script access on mail.google.com and web.whatsapp.com. It does not request access to other sites, system contacts, clipboard or browsing history. Local annotations are rendered in the host page and can be observed by that page. Outgoing conversions become part of the draft and the sent message, so the service and recipients can see them. Recipients may infer your time offset. Your email or chat provider handles drafts and messages under its own policies.

Pause with the Active switch. Remove saved contacts in People. Uninstall from Chrome to remove the extension's local settings and contacts. Removing the extension cannot recall sent text.
