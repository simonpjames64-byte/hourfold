# Hourfold for macOS

A native menu bar utility for macOS 13 or later. The prebuilt preview is for Apple silicon. It is locally signed and has not been notarized by Apple. macOS may block a downloaded copy. To build from source with Apple's Command Line Tools and Python 3, run `bash mac/build.sh` at the repository root. This downloads the pinned 2026f land boundaries and checks their SHA-256 before indexing. Allow several GB of memory for the one-time index build. Conversion and map lookup run offline. Connecting Slack profiles enables periodic read-only Slack API requests.

For distribution builds, set `HOURFOLD_SIGN_IDENTITY` to the name of your Developer ID Application certificate before running the build. Use the same identity for subsequent updates. An unavailable identity fails the build. The script does not notarize the result. Local builds without a certificate get a signature specific to the individual build.

## Set up the menu bar

1. Place Hourfold.app in its final folder and open it. Click the clock with two arrows in the menu bar. There is no Dock icon.
2. Turn on **Use device location**, then allow macOS Location Services when prompted. Use **Location privacy settings** to review permission. You can switch location off at any time. **Open at login** is optional and may require approval in System Settings.
3. Check the zone and its source in the menu. Choose **Convert a message…**, set the other person's time zone and select Sending or Receiving. Enter or paste text, check the result and use **Copy result**. Only the last chosen target zone is remembered. This works without Chrome. The manual converter is independent of automatic drafts.

The app requests a kilometer-scale fix on enable, launch, wake, system time-zone changes and approximately every ten minutes while running. Refresh manually after travel if needed. It looks up the coordinates in a bundled offline map and checks nearby points for a competing zone. If the reading is missing, stale, outside mapped land, too imprecise or ambiguous, the Mac clock provides the fallback. Boundary data and location accuracy can be imperfect. Check the displayed zone before relying on it.

## Automatic drafts

1. Open **Automatic drafts → Allow Accessibility…** in the menu bar. In **System Settings → Privacy & Security → Accessibility**, allow Hourfold. If needed, add the installed copy under Applications. Accessibility is a broad Mac permission. Recheck it after updating an ad hoc signed build.
2. Type “Call tomorrow at 7pm?” into an unsent supported draft. Leave the cursor at the end for about a second. When the recipient’s zone is unknown, Hourfold adds your own. No contact setup is needed.
3. Check **Automatic drafts** for the latest status. When you switch away, **Last check** can show the most recent decision for up to two minutes without displaying message text or recipient information. Turn individual apps on or off, or pause all automation there. **Open at login** is optional.
4. To override estimates, choose **Save a person’s time zone…**. Overrides are local to the Mac and separate from browser settings.

| App | How Hourfold tries to identify someone |
| --- | --- |
| Messages, including iMessage | Conversation title, labeled header, To field or a single adjacent recipient chip. A phone number may also supply an area-code estimate. |
| Apple Mail and Outlook | A single visible To token or address. Visible Cc, Bcc or multiple recipients lead to sender-only wording. |
| Slack desktop | A direct-message window title or explicit DM label. Workspace and unique name must match for a Slack API estimate. |
| Teams desktop | A recognizable chat title or direct-message label in the current Teams client. |
| Gmail, Outlook Web, Teams Web and WhatsApp Web | Install the [Chrome extension](../README.md#chrome). These pages are outside native Accessibility monitoring. |

In Messages, Hourfold listens for Accessibility value changes while the app is in front and also checks roughly every 100 ms. A draft ending in a question mark or exclamation point can be edited on the first check. A completed clock such as “7pm” gets a 140 ms pause, and a partial phrase such as “Call at 7” gets 400 ms. These are minimum pauses, not delivery deadlines. In other native apps, Hourfold checks approximately four times a second and waits at least 550 ms. It replaces one unambiguous time using macOS Accessibility selected-text editing.

After sleep or a user session change, Hourfold discards pending checks and reconnects to the active editor. It checks the screen and login session periodically and on app changes. This lets it resume when Messages stays in front and a wake notification goes missing. **Waiting for the active desktop** indicates that it is still paused. If a system request stalls for four seconds, Hourfold retires it and allows one replacement worker. A stale result cannot approve a new edit. If a draft edit fails, Hourfold makes up to two further attempts after checking the current draft, cursor and recipient again. It leaves successful edits and Undo alone.

Hourfold only edits the current draft. It cannot guarantee a change before a rapid Send. It never revises a sent message. [Apple’s editing feature](https://support.apple.com/guide/messages/ichtd68328c6/mac) is limited to eligible iMessages, and recipients can view edit history.

Some versions of Messages only accept an update to the whole compose field. In that case Hourfold limits edits to the Messages body with one line, fewer than 2,000 UTF-16 units, no attachment placeholder and the cursor at the end. Whole-field replacement can affect rich text. It checks focus, recipient, selection and draft again before editing. It never uses the clipboard, simulates typing, triggers Send or delays a send. Sending immediately can beat the edit. Unsupported rich editors, changes to app labels, localized interfaces, multiple times and ambiguous phrases can leave the text unchanged. The parser skips common quoted reply markers and signatures but cannot identify every format. Check the draft again if you change the date, recipient or context after an edit. To stop edits, uncheck **Enable automatic drafts**.

**Show focused incoming times** puts a local time next to the menu bar icon when an app exposes a focused read-only text item or selected message text. It does not scan full conversation histories. Apple Mail and Outlook require an explicit supported zone for this preview. Relative dates without a reliable timestamp are skipped. A native preview never edits received text.

## If nothing changes in Messages

1. Press ⌘N in Messages and leave **To** blank. Click the message body and type “Can we call tomorrow at 7pm?” Keep Messages in front with the cursor at the end for two seconds. Your own zone should appear. Delete the test and press Escape. A known same-zone contact or a time that already includes a zone can intentionally stay unchanged.
2. Open **Automatic drafts** and check **Enable automatic drafts** and **Messages**. The status can explain a skipped edit, such as a matching time zone, an existing label or the cursor position. If a clearly timed draft stays unchanged after wake, try **Reconnect draft monitoring**. It refreshes the editor connection without changing system permissions.
3. If you see **setup required** despite the switch being on, macOS may have retained an older build’s permission. Under **Privacy & Security → Accessibility**, remove the old Hourfold entry with the minus button. Add the installed copy with the plus button, enable it and reopen Hourfold.
4. If the stale entry persists, quit Hourfold. Running `tccutil reset Accessibility com.hourfold.menubar` removes only Hourfold’s Accessibility approval. Reopen Hourfold, choose **Automatic drafts → Allow Accessibility…** and approve the current build. This requires a fresh user grant.

## Optional automatic lookups

**Apple Contacts.** Choose **Automatic drafts → Allow Apple Contacts…** and approve access. If you previously declined, enable Contacts in System Settings, then enable **Look up Apple Contacts** in Hourfold. The app searches for an exact email, phone, name or nickname, including a unique first name of at least two characters. It prefers a recognized city, then a supported US state in one time zone, then a phone number. A shared name cannot identify a person. Multiple numbers with conflicting supported zones are skipped unless Messages exposes the specific number used.

**Phone estimates.** The offline table includes selected North American area codes, expanded using [NANPA geographic assignments](https://secure.nanpa.com/public-report/npa/geographic-use). Each included area code maps to one typical regional zone. The estimate can be wrong for people who move, keep an old number or live near a boundary. No lookup reveals live location. Choose the recipient before typing. A label already in the draft stays in place if you switch the recipient. Disable **Estimate from phone area codes** for more conservative behavior.

**Slack.** A single Slack workspace can provide profile time zones. This is optional and may need workspace administrator approval.

1. Create a workspace app using the included [Slack manifest](slack-manifest.json) at [Slack Apps](https://api.slack.com/apps). Its only requested bot scope is [users:read](https://docs.slack.dev/reference/scopes/users.read/). Install it in your workspace if authorized.
2. Choose **Automatic drafts → Connect Slack profiles…**. Enter the bot token in the secure field on your Mac only. Never put it in a chat, issue or repository.
3. Hourfold calls [auth.test](https://docs.slack.dev/reference/methods/auth.test/) and [users.list](https://docs.slack.dev/reference/methods/users.list/). It matches unique profile names in a matching workspace locally. It refreshes every four hours and stops using the directory after six hours without a successful refresh. A workspace with over 100 result pages is skipped. Select the Slack menu item to refresh or disconnect. Revoke the token in Slack if you no longer need it.

## Optional Chrome pairing

1. Load or update the 0.4.3 Chrome extension, reload its tabs and open its settings. Under **Connect the Mac menu bar app**, copy the extension ID.
2. Choose **Connect Chrome…** in the Hourfold menu and paste the ID. Only pair your own Hourfold extension. The app registers a native messaging host with Google Chrome for this Mac user.
3. In extension settings choose **Use Mac time zone** and grant native messaging access. Leave **Your time zone** on Automatic. A manual override takes priority. Chrome checks every two minutes while running. Select **Refresh connection** for an immediate check.

4. Optional Apple Contacts lookup for Chrome requires **Look up paired Chrome recipients** in the Mac Automatic drafts menu. Refresh the connection in Chrome after enabling it. With this setting, an email or phone number from the current draft can be sent to the paired native helper on this Mac. If the lookup has not finished by send time, the extension still uses available estimates or the sender label.

If the app moves, disconnect both sides and pair again. Before deleting the app, disconnect in the Mac menu to remove the Chrome host registration and current zone file. Disconnect in the extension to remove its optional permission and cached zone. Quit Hourfold and turn off its login item before uninstalling.

## Verification

Run `build/Hourfold.app/Contents/MacOS/Hourfold --self-test` from a Mac graphical session. It uses fictional inputs, private AppKit text views and fixed coordinates. Tests cover recipient matching, groups, time conversion, UTF-16 ranges, formatting, typing pauses, Undo, retries, stale workers, missed workspace notifications and automatic recovery on the actual main run loop. With an installed copy, `--health` reports permission, automation, login and desktop availability without reading a draft. It checks a new process. It cannot confirm that a running instance is receiving edits.

For a physical wake test, leave an empty test composer focused in Messages, close and reopen the lid, unlock the Mac and type an unsent question without switching apps. Verify the text changes once and clear it. Repeat after leaving Messages in the background through sleep. Live editors, travel, location permissions, Chrome pairing and login behavior need a consenting test device. See [the engineering walkthrough](../docs/DRAFT-EDITING.md) and [database attribution](NOTICE.txt).
