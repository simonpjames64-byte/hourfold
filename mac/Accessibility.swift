import AppKit
import ApplicationServices

// Only this boundary reads or edits another app. Never post keystrokes or invoke Send.
struct Element {
    let ref: AXUIElement
    func read(_ name:String) -> CFTypeRef? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ref,name as CFString,&raw) == .success else { return nil }
        return raw
    }
    func text(_ name:String) -> String { (read(name) as? String)?.clean ?? "" }
    func element(_ name:String) -> Element? {
        guard let obj = read(name), CFGetTypeID(obj) == AXUIElementGetTypeID() else { return nil }
        return Element(ref:obj as! AXUIElement)
    }
    var children:[Element] {
        ((read("AXChildren") as? [AXUIElement]) ?? []).map(Element.init)
    }
    func writable(_ name:String) -> Bool {
        var yes: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(ref,name as CFString,&yes) == .success && yes.boolValue
    }
    var selection:NSRange? {
        guard let raw = read("AXSelectedTextRange"), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(raw as! AXValue,.cfRange,&range), range.location >= 0, range.length >= 0 else { return nil }
        return NSRange(location:range.location,length:range.length)
    }
    func select(_ range:NSRange) -> Bool {
        var r = CFRange(location:range.location,length:range.length)
        guard let value = AXValueCreate(.cfRange,&r) else { return false }
        return AXUIElementSetAttributeValue(ref,"AXSelectedTextRange" as CFString,value) == .success
    }
    var hints:[String] {
        ["AXTitle","AXDescription","AXPlaceholderValue","AXHelp","AXIdentifier"].map(text).filter{ !$0.isEmpty }
    }
    var body:String? { read("AXValue") as? String }
    func stringForRange(_ range:NSRange) -> String? {
        var cf = CFRange(location:range.location,length:range.length)
        guard let param = AXValueCreate(.cfRange,&cf) else { return nil }
        var raw:CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(ref,"AXStringForRange" as CFString,param,&raw) == .success else { return nil }
        return raw as? String
    }
    // WebKit can expose only its character count and range API on the editor.
    var draftText:String? {
        if let value = body, !value.isEmpty { return value }
        if let count = read("AXNumberOfCharacters") as? Int, (1...12000).contains(count),
           let value = stringForRange(NSRange(location:0,length:count)), value.utf16.count == count { return value }
        if text("AXRole") == "AXWebArea" {
            let items = children
            if items.count == 1, items[0].text("AXRole") == "AXStaticText" { return items[0].body }
        }
        return nil
    }
    func same(_ other:Element?) -> Bool {
        guard let other else { return false }
        return CFEqual(ref,other.ref)
    }
}

struct NativeContext {
    let client:Client
    let pid:pid_t
    let app:Element
    let field:Element
    let window:Element
    let title:String
    let hints:[String]
    let role:String
    let editor:Bool

    static func focused(_ client:Client, _ pid:pid_t) -> NativeContext? {
        let app = Element(ref:AXUIElementCreateApplication(pid))
        AXUIElementSetMessagingTimeout(app.ref,0.12)
        guard let field = app.element("AXFocusedUIElement"),
              let window = app.element("AXFocusedWindow"),
              field.element("AXWindow").map({window.same($0)}) ?? true else { return nil }
        let role = field.text("AXRole"), sub = field.text("AXSubrole")
        guard !sub.lowercased().contains("secure") else { return nil }
        let hints = field.hints
        let editor = client.editor(role:role,label:hints.joined(separator:" "),subrole:sub)
        return NativeContext(client:client,pid:pid,app:app,field:field,window:window,title:window.text("AXTitle"),hints:hints,role:role,editor:editor)
    }
    func current() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier == pid, front.bundleIdentifier == client.rawValue,
              window.same(app.element("AXFocusedWindow")), field.same(app.element("AXFocusedUIElement")),
              title == window.text("AXTitle") else { return false }
        return field.hints == hints
    }
    func recipient() -> String? {
        switch client {
        case .slack, .teams: return client.peer(title:title,hints:hints)
        case .messages:
            if let id = client.peer(title:title,hints:hints) { return id }
            guard title.isEmpty || title.lowercased() == "messages" else { return nil }
            // Some versions only label the recipient on a conversation header.
            var labels:[String] = []
            var queue = Array(window.children.prefix(24)), inspected = 0
            while !queue.isEmpty && inspected < 50 {
                let node = queue.removeFirst()
                inspected += 1
                switch node.text("AXRole") {
                case "AXButton","AXStaticText":
                    labels += [node.text("AXDescription"),node.text("AXTitle")].filter { $0.matches(#"^(conversation with|messages with|message to)\s"#) }
                case "AXTextField","AXTokenField":
                    let tag = node.hints + [node.element("AXTitleUIElement")?.text("AXValue") ?? ""]
                    if tag.contains(where: { $0.matches(#"^to:?$"#) }) {
                        let tokens = node.children.filter { $0.text("AXRole") == "AXButton" }
                        guard tokens.count <= 1 else { return nil }
                        let recipient = tokens.first?.text("AXTitle") ?? node.text("AXValue")
                        if !recipient.isEmpty && !recipient.contains("\u{fffc}") { labels.append("To: " + recipient) }
                    }
                case "AXToolbar","AXGroup","AXSplitGroup": queue += node.children.prefix(20)
                default: break
                }
            }
            return client.peer(title:title,hints:labels)
        case .mail, .outlook:
            return mailRecipient()
        }
    }
    private func mailRecipient() -> String? {
        // Read only address controls, skipping message bodies, lists and toolbars.
        var queue = window.children, addresses:[String] = []
        var scanned = 0, sawTo = false
        let deadline = ProcessInfo.processInfo.systemUptime + 0.65
        while !queue.isEmpty {
            guard scanned < 150, ProcessInfo.processInfo.systemUptime < deadline else { return nil }
            let node = queue.removeFirst()
            scanned += 1
            if node.same(field) { continue }
            let role = node.text("AXRole")
            if ["AXGroup","AXSplitGroup","AXScrollArea","AXSplitterGroup","AXSheet","AXLayoutArea"].contains(role) {
                queue += node.children
                continue
            }
            guard ["AXTextField","AXComboBox","AXTextArea","AXTokenField"].contains(role) else { continue }
            let names = node.hints + [node.element("AXTitleUIElement")?.text("AXValue") ?? ""]
            let labels = names.map(Client.addressLabel)
            let to = labels.contains(where:{["to","to recipients","to field","to addresses","tofield","to address field"].contains($0)})
            let cc = labels.contains(where:{ $0.matches(#"^(?:bcc|cc|blind carbon copy|carbon copy)(?: |field|$)"#) })
            if !to && !cc { continue }
            let tokens = node.children.filter { ["AXButton","AXStaticText","AXToken","AXGroup"].contains($0.text("AXRole")) }
            let value = node.body?.clean
            guard tokens.count <= 1 else { return nil }
            if cc {
                guard tokens.isEmpty, value == "" else { return nil }
                continue
            }
            guard !sawTo else { return nil }
            sawTo = true
            if let token = tokens.first {
                let fragments = token.hints + [token.text("AXValue")]
                guard let identity = fragments.first(where:{$0.contains("@")}) ?? fragments.first(where:{!$0.isEmpty}),
                      value?.matches(#"[,;\n]"#) != true else { return nil }
                if let v = value, !v.isEmpty && v != "\u{fffc}" && !fragments.contains(v) && !v.contains(identity) { return nil }
                addresses.append(identity)
            } else if let value, !value.isEmpty && !value.contains("\u{fffc}") {
                addresses.append(value)
            }
        }
        return client.peer(title:title,hints:[],mailTo:addresses)
    }

    // Only allow a whole-value fallback on the exact, single-line Messages
    // compose field. Never flatten styled mail, Slack, attachments or transcripts.
    var plainMessagesField:Bool {
        client == .messages && editor && role == "AXTextField" &&
        field.text("AXIdentifier") == "messageBodyField" && field.writable("AXValue")
    }
    func apply(_ patch:Patch, draft:String, original:NSRange, peer:String?) -> Bool {
        if !field.writable("AXSelectedText") || !field.writable("AXSelectedTextRange") {
            guard plainMessagesField, draft.utf16.count < 2000,
                  !draft.contains("\n"), !draft.contains("\r"), !draft.contains("\u{fffc}"),
                  original.location == draft.utf16.count, original.length == 0,
                  current(), recipient() == peer, current(), field.selection == original,
                  field.body == draft else { return false }
            guard AXUIElementSetAttributeValue(field.ref,"AXValue" as CFString,patch.updated as CFString) == .success,
                  field.body == patch.updated else { return false }
            if current(), field.writable("AXSelectedTextRange") { _ = field.select(NSRange(location:patch.caret,length:0)) }
            return true
        }
        guard current(), recipient() == peer, current(), field.draftText == draft,
              field.selection == original, field.writable("AXSelectedTextRange"),
              field.writable("AXSelectedText"), field.select(patch.selection) else { return false }
        // If the user moved the caret or edited during the round trip, relinquish control.
        guard field.selection == patch.selection, field.draftText == draft, current(),
              (field.read("AXSelectedText") as? String ?? field.stringForRange(patch.selection)) == (draft as NSString).substring(with:patch.selection) else {
            if field.selection == patch.selection && field.draftText == draft && current() { _ = field.select(original) }
            return false
        }
        let success = AXUIElementSetAttributeValue(field.ref,"AXSelectedText" as CFString,patch.replacement as CFString) == .success
        if !success || field.draftText != patch.updated {
            if field.draftText == draft && field.selection == patch.selection && current() { _ = field.select(original) }
            return false
        }
        if current(), let after = field.selection, after.length == 0,
           after.location == patch.selection.location + patch.replacement.utf16.count {
            _ = field.select(NSRange(location:patch.caret,length:0))
        }
        return true
    }
}
