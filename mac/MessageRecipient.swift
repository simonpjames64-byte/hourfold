import Foundation

// Messages exposes the To field's chips as *siblings* of the text field on
// macOS 26. Never look for phone numbers in the sidebar or conversation text.
enum MessageRecipient {
    static func clean(_ value:String) -> String {
        value.replacingOccurrences(of:#"[\u200B-\u200F\u202A-\u202E\u2066-\u2069]"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"[\u2010-\u2015\u2212]"#,with:"-",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)^(?:to:|tel:|sms:|imessage:)\s*"#,with:"",options:.regularExpression).clean
    }
    static func address(_ value:String) -> String? {
        let s = clean(value)
        if s.matches(#"^[^\s,;<>@]+@[^\s,;<>@]+\.[^\s,;<>@]+$"#) { return s.lowercased() }
        guard s.matches(#"^\+?[\d\s().-]+$"#) else { return nil }
        let digits = s.filter { $0.isNumber }
        if digits.count == 10 && !s.hasPrefix("+") { return "+1" + digits }
        guard (8...15).contains(digits.count), s.hasPrefix("+") || (digits.count == 11 && digits.first == "1") else { return nil }
        return "+" + digits
    }

    static func parse(to:String, tokens:[String]) -> String? {
        guard tokens.count <= 1, to.filter({ $0 == "\u{fffc}" }).count <= 1 else { return nil }
        let visible = clean(to).replacingOccurrences(of:"\u{fffc}",with:"").clean
        guard !visible.matches(#"[,;\n]|\s\+\s|\band\b"#) else { return nil }
        let pieces = (tokens.first ?? "").components(separatedBy:",").map(clean).filter { !$0.isEmpty }
        // One chip often includes both a formatted number and its raw form.
        let ids = Set(([visible] + pieces).compactMap(address))
        guard ids.count <= 1 else { return nil }
        if let id = ids.first { return id }
        if !visible.isEmpty { return Client.single(visible.lowercased()) }
        guard pieces.count == 1 else { return nil }
        return Client.single(pieces[0].lowercased())
    }
}

extension NativeContext {
    func messagePeer() -> String? {
        let caption = MessageRecipient.clean(title)
        let generic = ["","messages","new message","new conversation"].contains(caption.lowercased())
        if !generic {
            guard let name = client.peer(title:caption,hints:hints) else { return nil }
            return MessageRecipient.address(name) ?? name
        }
        var queue = [window], seen = 0
        var header = [String]()
        while !queue.isEmpty && seen < 12 {
            let parent = queue.removeFirst()
            seen += 1
            let siblings = Array(parent.children.prefix(24))
            for (i,node) in siblings.enumerated() {
                if node.same(field) { continue }
                let role = node.text("AXRole")
                if ["AXTextField","AXTokenField"].contains(role),
                   (node.hints + [node.element("AXTitleUIElement")?.text("AXValue") ?? ""]).contains(where:{$0.matches(#"^to:?$"#)}) {
                    let neighbors = siblings.dropFirst(i+1).prefix(while:{$0.text("AXRole") == "AXPopUpButton"})
                    let nested = node.children.filter { ["AXButton","AXPopUpButton"].contains($0.text("AXRole")) }
                    let chips = nested + neighbors.filter { chip in !nested.contains(where:{$0.same(chip)}) }
                    let tokens = chips.map { chip in
                        ["AXDescription","AXTitle","AXValue"].map(chip.text).filter{!$0.isEmpty}.joined(separator:",")
                    }
                    Diagnostics.report("recipient",chips.count > 1 ? "group" : chips.isEmpty ? "to field" : "single chip")
                    return MessageRecipient.parse(to:node.text("AXValue"),tokens:tokens)
                }
                if role == "AXButton" {
                    if node.text("AXIdentifier") == "ConversationTitle" { header.append("Conversation with " + node.text("AXDescription")) }
                    else { header += node.hints.filter { $0.matches(#"^(conversation with|messages with|message to)\s"#) } }
                } else if ["AXGroup","AXSplitGroup","AXSplitterGroup","AXToolbar"].contains(role) &&
                    !["ConversationList","TranscriptCollectionView","MessageEntryView"].contains(node.text("AXIdentifier")) {
                    queue.append(node)
                }
            }
        }
        let help = field.text("AXHelp")
        if !help.isEmpty { return Client.single(MessageRecipient.clean(help)) }
        return client.peer(title:title,hints:header)
    }
}
