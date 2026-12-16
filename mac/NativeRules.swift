import Foundation
import JavaScriptCore

enum Client: String, CaseIterable {
    case messages = "com.apple.MobileSMS"
    case mail = "com.apple.mail"
    case outlook = "com.microsoft.Outlook"
    case teams = "com.microsoft.teams2"
    case slack = "com.tinyspeck.slackmacgap"

    var name: String {
        switch self {
        case .messages: return "Messages"
        case .mail: return "Apple Mail"
        case .outlook: return "Outlook"
        case .teams: return "Teams"
        case .slack: return "Slack"
        }
    }

    func editor(role: String, label: String, subrole: String) -> Bool {
        let hint = label.lowercased()
        guard !subrole.lowercased().contains("secure"),
              !hint.matches(#"\b(search|subject|password|address|filter|find|thread|reply in thread|channel topic)\b"#) else { return false }
        switch self {
        case .messages:
            return ["AXTextArea","AXTextField"].contains(role) &&
                hint.matches(#"\b(imessage|message|text message|messageinput|messageentry|messagebodyfield|compose)\b"#)
        case .mail:
            return ["AXWebArea","AXTextArea","AXGroup"].contains(role) &&
                hint.matches(#"\b(body|message body|compose message|mail editor|message content)\b"#)
        case .outlook:
            return ["AXWebArea","AXTextArea","AXGroup"].contains(role) &&
                hint.matches(#"\b(message body|email body|compose message|mail editor|message content|body of message)\b"#)
        case .teams:
            return ["AXTextArea","AXTextField","AXGroup"].contains(role) &&
                hint.matches(#"\b(type a message|write a message|new message|message composer|compose box|enter a message)\b"#)
        case .slack:
            return ["AXTextArea","AXTextField","AXGroup"].contains(role) &&
                hint.matches(#"\b(message|send a message|message input|message composer)\b"#)
        }
    }

    // Never derive identities from arbitrary draft or history text.
    func peer(title: String, hints: [String], mailTo: [String] = [], copied: Bool = false) -> String? {
        switch self {
        case .teams:
            guard !title.matches(#"\b(channel|meeting|general|activity|calendar)\b"#) else { return nil }
            let candidate = title.capture(#"^(?:Chat\s*\|\s*)?([^|]+?)\s*\|\s*(?:Chat\s*\|\s*)?Microsoft Teams$"#)
                ?? hints.compactMap { $0.capture(#"^(?:Chat with|Message to)\s+(.+)$"#) }.first
            return candidate.flatMap(Self.single)
        case .mail, .outlook:
            guard mailTo.count == 1, !copied else { return nil }
            let token = mailTo[0].clean
            guard !token.matches(#"[,;\n]"#) else { return nil }
            if let email = token.capture(#"^(?:[^<>@]*<)?([^<>\s@]+@[^<>\s@]+\.[^<>\s@]+)>?$"#) { return email }
            return Self.single(token)
        case .messages:
            let names = hints.compactMap { $0.capture(#"^(?:to:|conversation with|messages with|message to)\s*(.+)$"#) }
            let caption = title.replacingOccurrences(of: #"(?i)^Messages\s*[-–—:]\s*|\s*[-–—]\s*Messages$"#, with:"", options:.regularExpression)
            let values = Set((names.isEmpty ? [caption] : names).map { $0.clean.lowercased() })
            guard values.count == 1, let only = values.first else { return nil }
            return Self.single(only)
        case .slack:
            // Slack's DM title provides stronger evidence than a channel name.
            guard !title.matches(#"(^#|\(channel\)|\bthread\b)"#),
                  !hints.contains(where: { $0.matches(#"^(?:send a )?message\s+#"#) }) else { return nil }
            let dm = title.capture(#"^(?:\*\s*)?(.+?)\s+\((?:DM|direct message)\)(?:\s*[-–—|].*)?$"#)
            let labels = hints.compactMap { $0.capture(#"^(?:send a message to|message to|message|direct message with)\s+@?([^#]+)$"#) }
                .filter { !["input","composer","field","text"].contains($0.lowercased()) }
            guard dm != nil || hints.contains(where: { $0.matches(#"^(?:message @|direct message with )"#) }) else { return nil }
            let names = Set(([dm].compactMap{$0} + labels).map { $0.clean.lowercased() })
            guard names.count == 1, let name = names.first else { return nil }
            return Self.single(name)
        }
    }

    static func addressLabel(_ raw:String) -> String {
        let name = raw.lowercased().trimmingCharacters(in:CharacterSet(charactersIn:" :\n"))
        switch name {
        case "mail.tofield","lablel_to","label_to": return "to"
        case "mail.ccfield","label_cc": return "cc"
        case "mail.bccfield","label_bcc": return "bcc"
        default: return name
        }
    }
    static func single(_ s: String) -> String? {
        let name = s.clean
        guard !name.isEmpty, name.count <= 120,
              !name.matches(#"[,;\n&#]|\s\+\s|\b(and|others?|participants?|group|members?|recipients?)\b|^(messages|imessage|new message|new conversation|slack|mail|to:|unknown|compose|inbox|direct messages)$"#) else { return nil }
        return name
    }
}

extension String {
    var clean: String { trimmingCharacters(in:.whitespacesAndNewlines) }
    func matches(_ regex: String) -> Bool {
        range(of:regex,options:[.regularExpression,.caseInsensitive]) != nil
    }
    func capture(_ regex: String) -> String? {
        guard let match = try? NSRegularExpression(pattern:regex,options:.caseInsensitive)
                .firstMatch(in:self,range:NSRange(location:0,length:utf16.count)),
              let r = Range(match.range(at:1),in:self) else { return nil }
        return String(self[r]).clean
    }
}

struct Patch {
    let selection: NSRange
    let replacement: String
    let updated: String
    let caret: Int
}

final class NativeRules {
    private let js: JSContext
    init() {
        js = JSContext()!
        js.evaluateScript(try! String(contentsOf:resource("engine","js"),encoding:.utf8))
        js.evaluateScript("""
          function normalize(s){return Hourfold.key(s)}
          function cityName(s){return Hourfold.cityZone(s)||''}
          function infer(s,useArea){return Hourfold.resolve(s,{},'',useArea)?.zone || ''}
          function edits(s,from,to,reading){
            return Hourfold.convert(s,{from:from||undefined,to,incoming:reading}).edits
          }
        """)
    }
    func key(_ s: String) -> String {
        js.objectForKeyedSubscript("normalize").call(withArguments:[s]).toString()
    }
    func city(_ name:String) -> String? {
        let z = js.objectForKeyedSubscript("cityName").call(withArguments:[name]).toString() ?? ""
        return z.isEmpty ? nil : z
    }
    func area(_ id:String) -> String? {
        let z = js.objectForKeyedSubscript("infer").call(withArguments:[id,true]).toString() ?? ""
        return z.isEmpty ? nil : z
    }
    func automaticZone(_ id:String, client:Client, saved:[String:String], useArea:Bool, title:String) -> String? {
        if let savedZone = zone(id,client:client,saved:saved,useArea:false) { return savedZone }
        if client == .slack, let z = SlackProfiles.shared.zone(id,title:title) { return z }
        let k = key(id)
        let people = People.records(k)
        if let z = People.zone(id:k,people:people,rules:self,area:useArea) {
            Diagnostics.report("source","contact")
            return z
        }
        let result = useArea && client == .messages ? area(k) : nil
        Diagnostics.report("source",result == nil ? "unknown" : "number")
        return result
    }
    func zone(_ id: String, client: Client, saved: [String:String], useArea: Bool) -> String? {
        let k = key(id)
        if let z = saved[client.rawValue+"|"+k] ?? saved["*|"+k], TimeZone(identifier:z) != nil { return z }
        guard client == .messages, useArea else { return nil }
        let z = js.objectForKeyedSubscript("infer").call(withArguments:[id,true]).toString() ?? ""
        return z.isEmpty ? nil : z
    }
    private func edits(_ s: String, _ from:String, _ to:String, _ reading:Bool) -> [[String:Any]] {
        guard s.utf16.count <= 12000, s.contains(where: { $0.isNumber }) else { return [] }
        return js.objectForKeyedSubscript("edits").call(withArguments:[s,from,to,reading])?.toArray() as? [[String:Any]] ?? []
    }
    func incoming(_ text:String, from:String?, to:String) -> String? {
        // A selected historical message may not have a reliable date.
        guard !text.matches(#"\b(yesterday|tomorrow|today|tonight|\w+day)\b"#),
              let first = edits(text,from ?? "",to,true).first else { return nil }
        return first["label"] as? String
    }
    func patch(_ draft:String, caret:Int, from:String, to:String) -> Patch? {
        guard from != to, draft.utf16.count <= 12000, !draft.contains("\u{fffc}"),
              !draft.matches(#"(?i)\b(?:my time|your time)\b"#) else { return nil }
        let string = draft as NSString
        guard caret >= 0, caret <= string.length else { return nil }
        let stop = string.range(of:#"(?im)^(?:\s*>|On .+ wrote:|From:|Begin forwarded message:|--\s*$|Sent from my |[-_]{3,})"#, options:.regularExpression)
        let body = stop.location == NSNotFound ? draft : string.substring(to:stop.location)
        guard caret <= body.utf16.count else { return nil }
        let changes = edits(body,from,to,false)
        // A single atomic range keeps rich text outside it intact.
        guard changes.count == 1, let e = changes.first,
              let start = e["start"] as? Int, let end = e["end"] as? Int,
              let raw = e["raw"] as? String, let replacement = e["replacement"] as? String,
              start >= 0, end <= caret, end > start else { return nil }
        let range = NSRange(location:start,length:end-start)
        guard string.substring(with:range) == raw else { return nil }
        return Patch(selection:range,replacement:replacement,updated:string.replacingCharacters(in:range,with:replacement),
                     caret:caret + replacement.utf16.count - range.length)
    }
}

// A stable draft is handled once. Undoing a conversion suppresses reapplication.
struct QuietPeriod {
    var last: Int?
    var since: TimeInterval = 0
    var attempted: Int?
    var edited: Int?
    private(set) var retryAfter:TimeInterval = 0
    private var failureCount = 0
    // A focus race or an editor that is still waking up can reject an edit.
    // Only retry outright failures. Never retry a successful but unreadable
    // write, and never fight the user's Undo.
    mutating func record(_ result:DraftEdit, id:Int, updated:Int, at now:TimeInterval) {
        if result == .retry && failureCount < 2 {
            retryAfter = now + (failureCount == 0 ? 0.20 : 0.65)
            failureCount += 1
            return
        }
        attempted = id
        if result == .verified || result == .unconfirmed { edited = updated }
    }
    static func delay(_ draft:String, client:Client) -> TimeInterval {
        guard client == .messages else { return 0.55 }
        // Complete sentences can be processed on the first notification.
        // Avoid jumping into "7:30", "7pm ET" or a partially typed word.
        if draft.last == "?" || draft.last == "!" { return 0 }
        if draft.matches(#"(?:[ap]\.?m\.?|:\d{2}|tomorrow|today|tonight|morning|evening|afternoon)\.?$"#) { return 0.14 }
        return 0.40
    }
    mutating func ready(_ fingerprint: Int, at now:TimeInterval, delay:TimeInterval = 0.55) -> Bool {
        if last != fingerprint {
            if last != edited && last != attempted { attempted = nil; edited = nil }
            last = fingerprint
            since = now
            failureCount = 0
            retryAfter = 0
        }
        return now >= retryAfter && now - since >= delay && attempted != fingerprint && edited != fingerprint
    }
}
