import AppKit
import ApplicationServices

// Explicit, short-lived test mode. Only fixed capability flags and status
// codes go to stdout. Never emit examples, identities, text or window titles.
enum Diagnostics {
    private static let enabled = CommandLine.arguments.contains("--diagnose")
    private static let start = ProcessInfo.processInfo.systemUptime
    private static let lock = NSLock()
    private static var last = [String:String]()
    static func report(_ key:String, _ code:@autoclosure ()->String) {
        guard enabled, ProcessInfo.processInfo.systemUptime - start < 1200 else { return }
        let value = code()
        lock.withLock {
            if last[key] != value {
                last[key] = value
                let line = "\(Int(ProcessInfo.processInfo.systemUptime-start))s \(key) \(value)\n"
                try? FileHandle.standardOutput.write(contentsOf:Data(line.utf8))
            }
        }
    }
    static func health() {
        report("permissions","accessibility=\(AXIsProcessTrusted()) contacts=\(People.allowed)")
    }
}
