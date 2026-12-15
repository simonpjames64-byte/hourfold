# Hourfold for macOS

A native menu bar utility for macOS 13 or later. The prebuilt preview is for Apple silicon. It is locally signed and has not been notarized by Apple. macOS may block a downloaded copy. To build from source with Apple's Command Line Tools and Python 3, run `bash mac/build.sh` at the repository root. This downloads the pinned 2026f land boundaries and checks their SHA-256 before indexing. Allow several GB of memory for the one-time index build. The app runs offline after that.

## Set up the menu bar

1. Place Hourfold.app in its final folder and open it. Click the clock with two arrows in the menu bar. There is no Dock icon.
2. Turn on **Use device location**, then allow macOS Location Services when prompted. Use **Location privacy settings** to review permission. You can switch location off at any time. **Open at login** is optional and may require approval in System Settings.
3. Check the zone and its source in the menu. Choose **Convert a message…**, set the other person's time zone and select Sending or Receiving. Enter or paste text, check the result and use **Copy result**. Only the last chosen target zone is remembered. This works without Chrome. The manual converter is independent of automatic drafts.

The app requests a kilometer-scale fix on enable, launch, wake, system time-zone changes and approximately every ten minutes while running. Refresh manually after travel if needed. It looks up the coordinates in a bundled offline map and checks nearby points for a competing zone. If the reading is missing, stale, outside mapped land, too imprecise or ambiguous, the Mac clock provides the fallback. Boundary data and location accuracy can be imperfect. Check the displayed zone before relying on it.

## Automatic drafts

1. Open **Automatic drafts → Allow Accessibility…** in the menu bar. In **System Settings → Privacy & Security → Accessibility**, allow Hourfold. If needed, add the installed copy under Applications. Accessibility is a broad Mac permission. Recheck it after updating an ad hoc signed build.
2. Choose **Automatic drafts → Save a person’s time zone…**. Pick one app and enter the exact visible name, number or email. Use **All apps** only for phone numbers and email. A detected address may prefill the field. Save again to change the zone. The desktop contact list is separate from Chrome and is stored in this Mac account.
3. Type “Call tomorrow at 7pm?” in an unsent one-to-one draft with a saved person in another zone. Leave the cursor at the end for about a second. Look for both times before you send. Open **Automatic drafts** to check the status or disable an app. If the app cannot expose enough information, Hourfold skips the edit.
4. Optionally enable **Open at login**. Neither location permission nor a Chrome connection is needed for automatic native drafts.

| App | Recipient evidence | Limits |
| --- | --- | --- |
| Messages, including iMessage | A conversation title, labeled header or To token | Match the visible identifier. Selected North American phone area codes are an optional estimate. A named group can resemble an individual. |
| Apple Mail | A single To address or token in the compose window | Detected Cc/Bcc and multiple addresses cause a skip. Some compose windows or token formats cannot be read. Save the email when exposed. |
| Slack desktop | An identifiable DM window title or explicit direct-message label | Channels and conflicting names are skipped. Display names can collide across workspaces. Only save unique names. |

Hourfold checks the focused editor in the foreground app approximately four times a second. It waits for a stable draft and replaces one unambiguous time using macOS Accessibility selected-text editing. It checks focus, recipient, selection and draft again before editing. It never uses the clipboard, simulates typing, triggers Send or delays a send. Sending immediately can beat the edit. Unsupported rich editors, changes to app labels, localized interfaces, multiple times, unknown recipients and ambiguous phrases can leave the text unchanged. The parser skips common quoted reply markers and signatures but cannot identify every format. Check the draft again if you change the date, recipient or context after an edit. To stop edits, uncheck **Enable automatic drafts**.

**Show focused incoming times** puts a local time next to the menu bar icon when an app exposes a focused read-only text item or selected message text. It does not scan full conversation histories. Mail requires an explicit supported zone for this preview. Relative dates without a reliable timestamp are skipped. A native preview never edits received text.

## Optional Chrome pairing

1. Load or update the 0.2.0 Chrome extension, reload its tabs and open its settings. Under **Connect the Mac menu bar app**, copy the extension ID.
2. Choose **Connect Chrome…** in the Hourfold menu and paste the ID. Only pair your own Hourfold extension. The app registers a native messaging host with Google Chrome for this Mac user.
3. In extension settings choose **Use Mac time zone** and grant native messaging access. Leave **Your time zone** on Automatic. A manual override takes priority. Chrome checks every two minutes while running. Select **Refresh connection** for an immediate check.

If the app moves, disconnect both sides and pair again. Before deleting the app, disconnect in the Mac menu to remove the Chrome host registration and current zone file. Disconnect in the extension to remove its optional permission and cached zone. Quit Hourfold and turn off its login item before uninstalling.

## Verification

Run `build/Hourfold.app/Contents/MacOS/Hourfold --self-test` from a Mac graphical session. It uses fictional inputs, private AppKit text views and fixed coordinates. The tests cover recipient matching, groups, time conversion, UTF-16 ranges, formatting, pause and undo behavior. They do not validate real cross-process Accessibility writes. Live app editors, real travel, location permission prompts, Chrome pairing and login behavior must also be checked on a consenting test device. See [database attribution](NOTICE.txt).
