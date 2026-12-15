import Foundation

enum Bridge {
    static let name = "com.hourfold.zone"
    static let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    static let manifest = support.appendingPathComponent("Google/Chrome/NativeMessagingHosts/\(name).json")
    static let cache = support.appendingPathComponent("Hourfold/current.json")
    static let fm = FileManager.default
    static var paired: Bool { fm.fileExists(atPath: manifest.path) }

    static func pair(_ id: String) throws {
        guard id.range(of: "^[a-p]{32}$", options: .regularExpression) != nil,
              let path = Bundle.main.executableURL?.path else { throw CocoaError(.fileReadInvalidFileName) }
        let host: [String:Any] = ["name":name,"description":"Hourfold local time zone","path":path,
                                 "type":"stdio","allowed_origins":["chrome-extension://\(id)/"]]
        try fm.createDirectory(at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: host).write(to: manifest, options: .atomic)
    }
    static func clear() { try? fm.removeItem(at: cache) }
    static func publish(_ zone: String) throws {
        guard paired else { return }
        try fm.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        let record: [String:Any] = ["zone":zone,"at":Date().timeIntervalSince1970]
        try JSONSerialization.data(withJSONObject: record).write(to: cache, options: .atomic)
    }

    // Single request per Chrome process. Never start AppKit or location tracking here.
    static func serve(origin: String) {
        let input = FileHandle.standardInput
        guard let file = try? Data(contentsOf: manifest),
              let host = try? JSONSerialization.jsonObject(with: file) as? [String:Any],
              (host["allowed_origins"] as? [String]) == [origin],
              let prefix = try? input.read(upToCount: 4), prefix.count == 4 else { return }
        let count = Int(prefix.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
        guard count > 0, count < 256, let data = try? input.read(upToCount: count),
              let request = try? JSONSerialization.jsonObject(with: data) as? [String:String],
              request["action"] == "zone" || request["action"] == "contact" else { return }
        var reply = Data("{}".utf8)
        let prefs = UserDefaults.standard
        let contacts = prefs.bool(forKey:"useDirectory") && prefs.bool(forKey:"browserContacts") && People.allowed
        if request["action"] == "contact" {
            if contacts, let id = request["id"], id.count <= 150, id.matches(#"^(?:\+\d{8,15}|[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+)$"#) {
                let rules = NativeRules()
                let area = (prefs.object(forKey:"nativeArea") as? Bool ?? true) && request["area"] == "yes"
                if let z = People.zone(id:id,people:People.records(id),rules:rules,area:area) {
                    reply = try! JSONSerialization.data(withJSONObject:["zone":z])
                }
            }
        } else if let cached = try? Data(contentsOf: cache),
           let record = try? JSONSerialization.jsonObject(with: cached) as? [String:Any],
           let at = record["at"] as? Double, (0..<1200).contains(Date().timeIntervalSince1970-at),
           let zone = record["zone"] as? String, TimeZone(identifier: zone) != nil {
            reply = try! JSONSerialization.data(withJSONObject: ["zone":zone,"contacts":contacts])
        }
        var n = UInt32(reply.count).littleEndian
        FileHandle.standardOutput.write(Data(bytes: &n, count: 4) + reply)
    }
}
