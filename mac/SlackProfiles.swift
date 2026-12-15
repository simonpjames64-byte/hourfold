import AppKit
import Security

// Optional, read-only Slack integration. Match locally, without submitting a
// draft, search term, contact identifier or conversation to Slack.
struct SlackIndex {
    let workspace:String
    private var zones:[String:String] = [:]
    private var duplicates:Set<String> = []
    init(workspace:String) { self.workspace = workspace.lowercased().clean }
    mutating func add(_ record:[String:Any]) {
        guard record["deleted"] as? Bool != true, record["is_bot"] as? Bool != true else { return }
        let profile = record["profile"] as? [String:Any] ?? [:]
        let names = [record["name"],record["real_name"],profile["display_name"],profile["real_name"]]
            .compactMap { ($0 as? String)?.clean.lowercased() }.filter { !$0.isEmpty }
        let tz = record["tz"] as? String ?? ""
        for name in Set(names) {
            if zones[name] != nil || TimeZone(identifier:tz) == nil { duplicates.insert(name) }
            zones[name] = tz
        }
    }
    func zone(_ id:String, title:String) -> String? {
        let key = id.clean.lowercased()
        guard !workspace.isEmpty, !duplicates.contains(key),
              let org = title.capture(#"\((?:DM|direct message)\)\s*[-–—|]\s*(.+?)(?:\s*[-–—|]\s*\d+\+? new items?)?\s*[-–—|]\s*Slack$"#),
              org.lowercased() == workspace else { return nil }
        return zones[key]
    }
}

final class SlackProfiles: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    static let shared = SlackProfiles()
    private var index:SlackIndex?
    private var expires = Date.distantPast
    private var timer:Timer?
    private var generation = UUID()
    private var busy = false
    private var info = "Connect Slack profiles…"
    private let prefs = UserDefaults.standard
    private let lock = NSLock()
    private let query:[String:Any] = [
        kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"com.hourfold.menubar.slack",
        kSecAttrAccount as String:"workspace"
    ]
    var status:String { info }
    func zone(_ id:String, title:String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return Date() < expires ? index?.zone(id,title:title) : nil
    }
    func start() {
        guard prefs.bool(forKey:"slackConnected") else { return }
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval:4*3600,repeats:true) { [weak self] _ in self?.refresh() }
    }
    private func save(_ token:String) -> Bool {
        let attributes = [kSecValueData as String:Data(token.utf8)]
        let result = SecItemUpdate(query as CFDictionary,attributes as CFDictionary)
        if result == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = Data(token.utf8)
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            return SecItemAdd(item as CFDictionary,nil) == errSecSuccess
        }
        return result == errSecSuccess
    }
    private func token() -> String? {
        var request = query, result:CFTypeRef?
        request[kSecReturnData as String] = true
        guard SecItemCopyMatching(request as CFDictionary,&result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data:data,encoding:.utf8)
    }
    private func disconnect() {
        job?.cancel()
        generation = UUID()
        busy = false
        timer?.invalidate()
        prefs.removeObject(forKey:"slackConnected")
        lock.lock(); index = nil; expires = .distantPast; lock.unlock()
        let result = SecItemDelete(query as CFDictionary)
        info = (result == errSecSuccess || result == errSecItemNotFound) ? "Connect Slack profiles…" : "Check Slack key in Keychain…"
    }
    func configure() {
        let prompt = NSAlert()
        NSApp.activate(ignoringOtherApps:true)
        if prefs.bool(forKey:"slackConnected") {
            prompt.messageText = "Slack profile time zones"
            prompt.informativeText = info + "\nDisconnect to remove the Keychain entry and clear the in-memory directory."
            prompt.addButton(withTitle:"Refresh")
            prompt.addButton(withTitle:"Cancel")
            prompt.addButton(withTitle:"Disconnect")
            switch prompt.runModal() {
            case .alertFirstButtonReturn: refresh()
            case .alertThirdButtonReturn: disconnect()
            default: break
            }
            return
        }
        prompt.messageText = "Connect one Slack workspace"
        prompt.informativeText = "Optional. Enter your workspace’s read-only Slack app bot token with users:read. Hourfold stores it in Keychain and fetches profile names and time zones for local matching every four hours. No messages are sent to Slack."
        let field = NSSecureTextField(frame:NSRect(x:0,y:0,width:360,height:26))
        field.placeholderString = "Slack bot token"
        prompt.accessoryView = field
        prompt.window.initialFirstResponder = field
        prompt.addButton(withTitle:"Connect")
        prompt.addButton(withTitle:"Cancel")
        guard prompt.runModal() == .alertFirstButtonReturn else { return }
        let value = field.stringValue.clean
        field.stringValue = ""
        guard value.hasPrefix("xoxb-"), !value.matches(#"\s"#), save(value) else {
            let error = NSAlert()
            error.messageText = "Could not save the Slack bot token in Keychain."
            error.runModal()
            return
        }
        prefs.set(true,forKey:"slackConnected")
        start()
    }
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void) { completionHandler(nil) }
    private func fetch(_ credential:String) async throws -> SlackIndex {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 15
        let session = URLSession(configuration:config,delegate:self,delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        func call(_ method:String, cursor:String = "") async throws -> [String:Any] {
            var url = URLComponents(string:"https://slack.com/api/"+method)!
            if method == "users.list" {
                var params = [URLQueryItem(name:"limit",value:"200")]
                if !cursor.isEmpty { params.append(URLQueryItem(name:"cursor",value:cursor)) }
                url.queryItems = params
            }
            var request = URLRequest(url:url.url!)
            request.setValue("Bearer "+credential,forHTTPHeaderField:"Authorization")
            request.httpMethod = "POST"
            let (data,response) = try await session.data(for:request)
            guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 8_000_000,
                  let payload = try JSONSerialization.jsonObject(with:data) as? [String:Any],
                  payload["ok"] as? Bool == true else { throw URLError(.badServerResponse) }
            return payload
        }
        let auth = try await call("auth.test")
        guard let workspace = auth["team"] as? String, !workspace.isEmpty else { throw URLError(.cannotParseResponse) }
        var catalog = SlackIndex(workspace:workspace), cursor = ""
        for _ in 0..<100 {
            try Task.checkCancellation()
            let data = try await call("users.list",cursor:cursor)
            guard let users = data["members"] as? [[String:Any]] else { throw URLError(.cannotParseResponse) }
            for member in users { catalog.add(member) }
            cursor = (data["response_metadata"] as? [String:Any])?["next_cursor"] as? String ?? ""
            if cursor.isEmpty { return catalog }
        }
        throw URLError(.dataLengthExceedsMaximum)
    }
    private var job:Task<Void,Never>?
    private func refresh() {
        guard !busy, prefs.bool(forKey:"slackConnected") else { return }
        guard let value = token() else { info = "Slack · check Keychain…"; return }
        let run = generation
        busy = true
        info = "Slack · refreshing profiles…"
        job = Task { @MainActor in
            let result = try? await fetch(value)
            guard generation == run else { return }
            busy = false
            if let result {
                lock.withLock { index = result; expires = Date().addingTimeInterval(6*3600) }
                info = "Slack profiles · connected…"
            } else { info = "Slack · refresh failed…" }
        }
    }
}
