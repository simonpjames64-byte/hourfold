# Hourfold

A local-first scheduling assistant for Mac and Chrome. The Mac utility follows your time zone with permission and converts text on demand. The extension adds automatic edits and incoming notes in Gmail and WhatsApp Web. No account or backend. Source code is MIT licensed.

> **You type in Chicago** — Can we call tomorrow at 7pm?  
> **Your contact in New York receives** — Can we call tomorrow at 7pm my time (8pm your time)?

When you receive a message from that contact saying “Call at 4pm”, a separate note shows “4pm → 3pm your time”. The original message stays intact.

![Hourfold settings with the Chicago to New York preview](docs/settings.png)

## Mac menu bar app

[Download for Apple silicon](https://github.com/simonpjames64-byte/hourfold/releases/latest/download/Hourfold-Mac.zip) · [Setup and build instructions](mac/README.md)

Open Hourfold and click the clock with two arrows. Enable **Use device location** to follow your time zone using an offline map. Convert a message directly in the menu or pair with the Chrome extension. The Mac preview is ad hoc signed and not Apple-notarized. Downloaded copies may be blocked. The [boundary database](mac/NOTICE.txt) is separately licensed under ODbL.

## Try it in Chrome

1. [Download the extension ZIP](https://github.com/simonpjames64-byte/hourfold/releases/latest/download/hourfold-chrome.zip) and unzip it. Alternatively, clone this repository and use the `extension` folder.
2. Open `chrome://extensions`, turn on **Developer mode**, choose **Load unpacked**, and select the folder containing `manifest.json`. Keep that folder in place.
3. Check the live preview that opens. The sender defaults to your computer's time zone, or the paired Mac's zone in Automatic mode. Under **People**, enter your contact’s email address or full phone number and city or IANA time zone. Choose **Save**. Reuse the same identifier to change it.
4. Refresh any Gmail and WhatsApp Web tabs already open. Test first with a trusted contact. Use the normal Send button or keyboard shortcut. To pause or change settings, click the Hourfold extension icon.

The preview is a simulation. It works even while live processing is paused. The extension never initiates a send or edits an already-delivered message.

## What the prototype understands

- English times such as “7pm”, “7:30 PM”, “at 19:15”, “7 tomorrow morning” and “dinner at 7”. A bare “call at 7 tomorrow” stays unchanged because both AM and PM are plausible. Inference uses words in the same text segment, without saving conversation history.
- Today, tonight, tomorrow and full weekday names. A weekday means the next occurrence including today. Unqualified times use the sender's current calendar day, or the message date for incoming text when available. Different dates get an explicit destination day and date. The browser's time-zone data handles daylight saving changes. Repeated and nonexistent source times are skipped.
- Incoming US zone abbreviations, GMT and UTC can work without a saved contact. ET, CT, MT and PT follow US seasonal changes. EST, EDT, CST, CDT, MST, MDT, PST and PDT use their literal US offsets. International uses of those abbreviations can differ.
- Matching local times need no added wording. Outgoing messages with recognized existing zone labels, unsupported dates, ranges, ambiguous times, or missing recipients are generally left alone.

## How contacts are resolved

1. A saved email or number takes priority. Store both separately if you use both channels.
2. If a host exposes a recognized city through a supported profile location attribute, Hourfold can use it. These fields are often absent. No address book or private profile API is queried.
3. Selected US and Canadian area codes provide a rough fallback for visible numbers. Mobile numbers travel. Turn this off in Preferences if you need certainty. A ten-digit local number is treated as North American.

Gmail needs one identifiable recipient. WhatsApp Web needs a one-to-one chat with a **phone number visible in the header**. Name-only chats are skipped for contact lookup. The prototype does not map display names to people.

## Reliability and privacy

This is an unpacked developer preview. Automated browser tests use offline replicas of the relevant page elements. Live Gmail and WhatsApp delivery has **not** been verified. Host markup, language, custom keyboard behavior, rich-text editor state, or early send handlers can cause missed edits. Multi-recipient detection depends on visible recipient markup. Group conversations, scheduled sends, split formatting, historical message dates and complex prose are outside the reliable scope. Always verify important appointments.

Read the [privacy and permissions notes](PRIVACY.md). Uninstall the extension to clear local extension storage. Delete individual entries with **Remove**.

## Development

- `extension/engine.js` contains the pure contact resolver, English parser and wall-clock conversion. It returns text edits with offsets. Reuse it in future clients.
- `extension/content.js` handles each site's draft, send gestures and incoming notes. The extension runs in matching tabs only.
- `extension/settings.*` handles local preferences, contacts and an interactive preview. `worker.js` opens settings on install or toolbar click.
- Run `node --test tests/engine.test.cjs` with Node 22. No dependencies are required.
- For browser fixtures, install Playwright locally with `npm install --no-save --package-lock=false playwright-core@1.53.1`, then run `npx playwright-core install chromium` and `node tests/browser.cjs`. To use an existing Chrome for Testing executable, set `CHROME_PATH`. Tests launch a disposable profile, intercept page requests and use fictional data.
- Before expanding distribution, validate sent copies in real test accounts, test localized editors and screen readers, audit ambiguous phrases, and add regression fixtures for host changes. See [platform roadmap](docs/ROADMAP.md).

[MIT license](LICENSE)
