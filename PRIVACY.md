# Hourfold privacy notes

Mac 0.4.4 and Chrome 0.4.3

## Drafts and received messages

Conversion runs on the device. There is no Hourfold backend, analytics or remote inference. Hourfold does not initiate sends, log keystrokes or keep a message archive. A change becomes part of your draft, which your messaging provider can store or sync. Sent text reveals your time zone or offset and may reveal a recipient’s offset. A preview can be visible during screen sharing.

## Mac

Accessibility is a broad macOS permission. Hourfold uses it for the frontmost enabled app among Messages, Mail, Outlook, Teams and Slack. While Messages is in front, a value change notification can trigger an immediate check of the focused control. Hourfold does not intercept Send. It inspects focused controls, labels, titles, relevant recipient fields, selection and draft text. Incoming previews may also inspect focused read-only text or selected text. Automatic editing uses selected-text replacement where available. Messages may require replacing the value of the focused single-line compose field. The separate manual converter only writes to the clipboard when you choose Copy.

Hourfold checks whether the screen is active and the current user is at the console to pause or resume monitoring. These checks and the time spent asleep stay in memory. Explicitly launching with `--diagnose` prints local status changes for up to 20 minutes of awake time. These include elapsed time, permissions, monitor recovery, which supported app is active, editor capabilities, whether a zone was resolved and edit outcomes. This mode omits names, addresses, titles and message content. Normal launches leave it off.

The app keeps brief state in memory including a draft fingerprint and detected recipient. The menu can show the latest decision for up to two minutes after you leave an editor. This status includes the app name and the reason for an edit or skip. It omits the draft, names and numbers. Hourfold discards pending checks on sleep or user changes. User defaults store settings, optional saved contact identifiers and their time zones. Use **Automatic drafts → Forget a person** to remove overrides. Pause automation, turn off individual apps or disable incoming previews from the same menu. Revoke system permissions in Privacy & Security.

**Location.** Off by default. With permission, Hourfold requests approximate positions from macOS and uses an offline map. Hourfold does not save coordinates, maintain a location history or call a geocoding service. macOS manages its underlying location service.

**Apple Contacts.** Optional. A matching person’s names, emails, phone numbers, postal cities, states and country fields are processed locally. Hourfold queries candidate contact cards for a specific identifier. It does not copy the address book to disk or upload it. Turning the feature off stops further queries.

**Slack profiles.** Optional. Only after connecting, the app stores a bot token in macOS Keychain and contacts Slack’s API to verify the workspace and fetch paginated member profiles. Slack sees standard request information and the authorization credential. The API can return more profile fields than Hourfold uses. Hourfold keeps only a workspace name, a name-to-zone index and duplicate markers in memory. Drafts, selected conversation names and Apple Contacts are never sent to Slack by the lookup. Disconnect in Hourfold to stop refreshes and remove the local token. Disconnect before deleting the app. Revoke workspace authorization separately in Slack.

## Chrome

Chrome site access covers Gmail, WhatsApp Web and the Outlook and Teams hosts listed in the [manifest](extension/manifest.json). The extension examines relevant draft, message, contact, profile and date fields. Incoming notes are rendered in the page and may be observable by that site. There is no remote code. Chrome local storage holds settings, optional contact identifiers and overrides. These are readable within your browser profile and shared across matching accounts in that profile. Delete overrides under People or uninstall to clear extension storage.

**Mac pairing.** Optional native messaging permits one paired extension ID. The Mac writes the host path and ID to ~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.hourfold.zone.json. It overwrites ~/Library/Application Support/Hourfold/current.json with the current zone and timestamp. Records over 20 minutes old are rejected. The file is removed on normal quit or disconnection. Chrome caches the latest zone and refresh time, ignoring readings older than five minutes.

**Paired contact lookup.** Separately opt in on the Mac. The extension can pass a recipient email or phone number to the local native helper while composing. The helper returns only a zone when available. No message body or contact card crosses the bridge. The extension caches up to 32 identifiers and lookup results in tab memory with a one-minute validity window. Disconnect on both sides to remove the host registration and Chrome’s optional permission.
