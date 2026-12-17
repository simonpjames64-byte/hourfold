# How Hourfold edits another app's draft

When you type in Messages, the characters still belong to Messages. Hourfold runs in a separate process. With Accessibility permission, it can ask macOS for a reference to the focused control, read specific attributes, and ask the host to change writable ones. Messages draws the result in its own editor. The menu bar icon controls Hourfold. No transparent window, screen scraping, keyboard hook or injected code is involved in the native edit.

## One keystroke through the system

```mermaid
sequenceDiagram
    participant M as Messages
    participant A as Hourfold main run loop
    participant W as Serial worker
    participant J as Local JavaScriptCore
    M-->>A: Accessibility value changed
    Note over A: A timer also checks for missed events
    A->>A: Check session, frontmost PID, app switches and permission
    A->>W: Check this editor under this session
    W->>M: Read focused window, field, text and selection
    M-->>W: Current draft and caret
    W->>W: Check quiet period and resolve recipient
    W->>J: convert(text, {from, to})
    J-->>W: Source range and replacement
    W->>M: Reread focus, recipient, selection and text
    alt Still current and writable
        W->>M: Set selected text or a guarded whole value
        M-->>W: Read back changed text
        W-->>A: Verified, unconfirmed or rejected
    else Someone typed or changed focus
        W-->>A: Discard the stale edit
    end
```

### Process and events

1. [`main.swift`](../mac/main.swift) creates an AppKit `NSApplication` with the `.accessory` activation policy and an `NSStatusItem`. The app's `LSUIElement` flag is in [Info.plist](../mac/Info.plist). `app.run()` services the main run loop while no window is open. Optional login registration uses `SMAppService.mainApp`. Closing a menu leaves the process alive.
2. [`Automation.start`](../mac/Automation.swift) registers for foreground changes and creates a repeating 250 ms main-run-loop timer. `poll` checks the frontmost app's bundle identifier and process ID, the user's per-app settings and `AXIsProcessTrusted()`. The native allowlist lives in [`Client`](../mac/NativeRules.swift). Chrome is handled separately.
3. While Messages is in front, `observeMessages` calls `AXObserverCreate` for that process and subscribes to `kAXValueChangedNotification`. `CFRunLoopAddSource` attaches the observer to the main run loop. Its callback signals that something changed. It never treats a notification as permission to write, or assumes that the changed control is the composer. The worker reads the current field again. A Messages check also schedules another check within roughly 100 ms of completion.
4. A serial `DispatchQueue` keeps slow cross-process reads, contact matching and JavaScript off the main thread. An event arriving during a check sets a pending flag. One fresh check handles the burst. This avoids a backlog of edits to obsolete drafts.

### Reading across the process boundary

[`NativeContext.focused`](../mac/Accessibility.swift) starts with the host PID. The following is a simplified version of the read path using the repository's `Element` wrapper.

```swift
let app = Element(ref: AXUIElementCreateApplication(pid))
AXUIElementSetMessagingTimeout(app.ref, 0.12)
guard let field = app.element("AXFocusedUIElement"),
      let window = app.element("AXFocusedWindow"),
      let original = field.selection, original.length == 0,
      let draft = field.draftText else { return }
```

`Element.read` uses `AXUIElementCopyAttributeValue`. The references identify controls owned by the host app. A control may disappear between two calls. The adapter checks roles, subroles, identifiers and labels to distinguish a composer from a search box, password field or conversation history. It normally reads `AXValue` and unpacks `AXSelectedTextRange` from an `AXValue` carrying a `CFRange`. Some WebKit editors expose only range-based reads. Unknown controls and unsupported writes are skipped.

### Recognizing a pause

[`QuietPeriod`](../mac/NativeRules.swift) stores a process-local fingerprint of the draft, home zone and relevant settings. Each different fingerprint restarts an uptime-based timer. This is a trailing debounce over observed values. The app does not record individual keys. A separate context key tracks the host, field and window metadata.

| Observed ending | Minimum stable interval |
| --- | ---: |
| Messages question or exclamation mark | 0 ms |
| Messages completed clock or recognized date word | 140 ms |
| Other Messages text | 400 ms |
| Other supported native editors | 550 ms |

These figures exclude time waiting on the host, processing, contact lookup and read-back. A zero delay makes an edit eligible on the first observation. A fast Send can still win.

### Computing a patch

Consider a test draft typed in Chicago for a fictional 212 number in New York.

```text
How does tomorrow at 2 work?
                     ^
                     UTF-16 offset 21
```

[`MessageRecipient`](../mac/MessageRecipient.swift) can parse a single recipient chip in the To field. [`NativeRules.automaticZone`](../mac/NativeRules.swift) prefers a saved override, then eligible profile or [Contacts](../mac/People.swift) information, then an area code for Messages. A phone number gives an estimate. It cannot establish a person's current location.

`NativeRules` hosts [the shared JavaScript engine](../extension/engine.js) in a local `JSContext`. It calls `Hourfold.convert`, which returns both the changed string and structured edits. For a day when either reading of the bare hour gives the same one-hour difference, the result is equivalent to the following.

```text
original caret   28
replace          [21, 22)     "2"
replacement      "2 my time (3 your time)"
new caret        28 + 23 - 1 = 50
updated draft    "How does tomorrow at 2 my time (3 your time) work?"
```

JavaScript string offsets, `NSString` ranges and the editor's selection all use UTF-16 code units. Swift `String.count` counts grapheme clusters. Using it directly would shift the edit after many emoji. The native adapter requires one unambiguous change before the caret, checks the source substring and protects common reply and signature boundaries.

### Committing an edit

[`NativeContext.apply`](../mac/Accessibility.swift) checks settable attributes and validates the current PID, window, field, title, recipient, text, selection and session again.

* **Range editing.** Set `AXSelectedTextRange`, check that the selected text is exactly the expected source, then use `AXUIElementSetAttributeValue` to write `AXSelectedText`. Preserve surrounding rich text. Restore the adjusted caret only if it remains where the write put it.
* **Plain Messages fallback.** Some Messages versions expose a settable `AXValue` on `messageBodyField` but reject selected-text replacement. Only that exact, writable, single-line Messages field qualifies. Require an empty selection at the end, fewer than 2,000 UTF-16 units and no attachment marker. Replace its value and read it back. This path can lose formatting.
* **Race handling.** Accessibility provides separate reads and writes. Another edit can land between them. Read-back detects mismatches but cannot make the operation atomic. A rejected edit can have two retries. An accepted write with an unreadable result is left alone. Fingerprints suppress repeating a successful edit or immediately undoing the user's Undo in the same context.

An incoming preview uses a separate read-only path. It can update Hourfold's menu bar label. Neither path sends a message or changes a delivered copy.

### Sleep, focus and slow replies

[`DraftLifecycle`](../mac/DraftLifecycle.swift) invalidates the current session on sleep and session transitions. A new worker and observer replace the old ones. A late result cannot become the current worker's result. The heartbeat checks desktop availability even if monitoring was suspended. It compares clocks that include and exclude system sleep so a worker can detect a sleep interval before the main run loop receives events. A request stalled for four seconds loses its session. At most two unfinished calls can coexist, bounding the cost of a misbehaving app.

### Reusing this for a one-second prompt rewrite

A future prompt adapter would need explicit support for each target editor. The reusable part is the observe, snapshot, validate and write sequence. Keep model inference separate from the permission to edit a field. Hourfold currently has no AI integration.

```text
on new input or focus change
    advance revision and cancel any previous task
    snapshot the allowed editor, conversation, selection and text
    wait for 1 second of unchanged input
    if still current, ask a local model for a proposed rewrite
    reject the result if its revision or session has expired
    reread the editor and require an exact match to the snapshot
    validate the proposed text, apply once, read back and suppress echoes
```

A cancellation request alone cannot stop every inference. A revision also handles the case where you edit A to B and back to A while the first request is running. Scope that revision to the editor and conversation. Retain original text only in memory for a bounded Undo, skip input-method composition and secure fields, and avoid changing the user's intent. For an RCRQ rewrite, a template can structure supplied facts and mark absent inputs as questions. A model proposing new content should return text only. It receives no Accessibility handle, no permission to select a different target and no ability to send.

A preview overlay would be an optional display surface for comparing versions. The editor adapter would still perform the final write. For a web AI interface, a site-specific content script can observe `input` and composition events and validate the actual editor. [Hourfold's existing Chrome adapter](../extension/content.js) uses capture-phase handlers for supported Send clicks and shortcuts. It does not implement the proposed one-second AI flow.

### Reproduce the checks

On a Mac, run `bash mac/build.sh` and `build/Hourfold.app/Contents/MacOS/Hourfold --self-test`. [NativeChecks.swift](../mac/NativeChecks.swift) exercises synthetic recipients, UTF-16 offsets, private text views, retries, session changes, missing wake events and the main-run-loop timer. Use the [unsent wake test](../mac/README.md#verification) for real editor behavior.
