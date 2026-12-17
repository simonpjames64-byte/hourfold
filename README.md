# Hourfold

Hourfold adds time zones to scheduling messages as you write. No saved contacts are required. Draft processing stays on the device and Hourfold never initiates a send.

| You type in Chicago | What a supported outgoing draft shows |
| --- | --- |
| Call tomorrow at 7pm? | **Known New York recipient** · Call tomorrow at 7pm my time (8pm your time)? |
| Call tomorrow at 7pm? | **Unknown recipient or group** · Call tomorrow at 7pm Central time? |
| Can we call at 7 tomorrow? | **New York recipient** · Can we call at 7 my time (8 your time) tomorrow? |
| Does 7:30 work tomorrow? | **New York recipient** · Does 7:30 my time (8:30 your time) work tomorrow? |
| Can we call at 7 tomorrow? | **Unknown recipient** · Can we call at 7 Central time tomorrow? |

If the other person's time is known and identical, Hourfold leaves it alone. For an unknown recipient, common North American zones get a regional label. Other zones use the event’s UTC offset, including daylight saving changes. When AM and PM give the same clock change and both stay in the same half of the same day, Hourfold can show both hours without guessing AM or PM. Ambiguous conversions are skipped.

## Get started

| Client | Apps | How it works |
| --- | --- | --- |
| [Mac menu bar app](https://github.com/simonpjames64-byte/hourfold/releases/latest/download/Hourfold-Mac.zip) | Messages including iMessage, Apple Mail, Outlook, Slack, Teams | Checks Messages on draft changes and other native apps after a short pause. Requires Accessibility permission. |
| [Chrome extension](https://github.com/simonpjames64-byte/hourfold/releases/latest/download/hourfold-chrome.zip) | Gmail, Outlook Web, Teams Web, WhatsApp Web | Checks supported Send clicks and keyboard shortcuts. No Mac app required. |

**Developer preview.** Unsent Messages drafts on macOS 26.6 verified the 212 area code, automatic sender labels and preservation of explicit zones. Other checks include synthetic fixtures and private Mac text views. Delivery and compatibility across app versions remain unverified. Host markup, accessibility controls, localization, fast sends and rich formatting can prevent edits. Review important appointments before sending.

### Mac

Download the Mac ZIP, unzip it and place Hourfold.app in Applications. Open Hourfold and click the clock with two arrows. Under **Automatic drafts**, allow Accessibility. Choose the recipient first. Try a draft ending in “Call at 7pm?” and look for the edit before sending. Hourfold never delays Send or changes delivered messages. If an update leaves **setup required** visible, [refresh the Accessibility permission](mac/README.md#if-nothing-changes-in-messages). Use **Open at login** to keep Hourfold available. The Mac app reconnects after wake. Check **Automatic drafts** for a reason if a draft stays unchanged.

Contacts, Slack profiles and travel detection are optional. Without them, the sender label still works. The Apple silicon build requires macOS 13 or later. It is locally signed and has not been notarized by Apple. Downloaded copies may be blocked. See [Mac setup and build instructions](mac/README.md).

### Chrome

1. Unzip the Chrome package. Open `chrome://extensions`, enable **Developer mode**, choose **Load unpacked** and select the folder containing `manifest.json`. Alternatively, use this repository’s `extension` folder.
2. For an existing unpacked installation, update the files in the same folder, click **Reload**, then approve the expanded site access if Chrome asks. Keeping the same folder helps retain settings and the extension ID.
3. Refresh open mail and chat tabs. In the preview, select **Unknown zone** as the destination to try the fallback. Saving a contact is optional.
4. Use your usual Send gesture. The extension can also show a local time below a received message when the source zone is known. It does not edit received text.

![Extension settings and conversion preview](docs/settings.png)

## How zones are chosen

- Sender time comes from the device, the optional Mac location lookup or a browser override.
- The Mac app checks optional saved overrides, matching Slack profiles, Apple Contacts and supported phone area codes. Browser integrations can use saved overrides, available page metadata, optional paired Mac contact lookups and area codes. A phone area code or postal address is an estimate. People move and travel.
- Unresolved recipients and detected multiple recipients get a sender-only label. Group detection depends on what the editor exposes. A named group or shared display name can resemble an individual.
- Hourfold recognizes English scheduling phrases, explicit AM/PM, contextual phrases such as “dinner at 7”, 24-hour times, today, tomorrow and weekday names. Unsupported dates, ranges, existing time-zone labels and ambiguous clock transitions can be skipped. Incoming previews need a known source zone or a supported explicit zone. Check [privacy and permissions](PRIVACY.md).

## Development

See [How Hourfold edits another app's draft](docs/DRAFT-EDITING.md) for the Swift call path, a worked text range and how to handle a slow rewrite. The shared engine is in `extension/engine.js`. Browser adapters live in `extension/content.js`. Mac integrations and diagnostics are in `mac/`. Source code is [MIT licensed](LICENSE). The [offline boundary data](mac/NOTICE.txt) is separately licensed under ODbL.

- Run `node --test tests/engine.test.cjs` with Node 22.
- For offline browser fixtures, install `npm install --no-save --package-lock=false playwright-core@1.53.1`, then run `npx playwright-core install chromium` and `node tests/browser.cjs`. Set `CHROME_PATH` to use an existing Chrome for Testing executable.
- On macOS run `bash mac/build.sh` and `build/Hourfold.app/Contents/MacOS/Hourfold --self-test`. The tests use synthetic identities and never query your personal contacts or Slack workspace.
