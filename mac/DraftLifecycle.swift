import AppKit

enum DraftDesktop {
    // RAW clocks have the same rate. Only the continuous one advances in
    // system sleep. Their difference is independent of wall-clock changes.
    static func sleepTime() -> TimeInterval {
        let elapsed = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        let awake = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        return (Double(elapsed) - Double(awake)) / 1e9
    }

    static func available() -> Bool {
        let display = CGMainDisplayID()
        guard CGDisplayIsAsleep(display) == 0, CGDisplayIsActive(display) == 1,
              let values = CGSessionCopyCurrentDictionary() as? [String:Any] else { return false }
        return isCurrentUser(values)
    }
    static func isCurrentUser(_ values:[String:Any]) -> Bool {
        // A display can wake for another account. Require positive console
        // and login state. Treat a reported screen lock as an extra veto.
        values[kCGSessionOnConsoleKey as String] as? Bool == true &&
        values[kCGSessionLoginDoneKey as String] as? Bool == true &&
        values[kCGSessionUserIDKey as String] as? UInt32 == getuid() &&
        values["CGSSessionScreenIsLocked"] as? Bool != true
    }
}

// A lookup or Accessibility request may return after the Mac has slept.
// Invalidate its permission to edit before replacing the worker that owns it.
final class DraftSession {
    private let lock = NSLock()
    private var valid = true
    private let sleepTime:()->TimeInterval
    private let baseline:TimeInterval
    init(sleepTime:@escaping ()->TimeInterval) {
        self.sleepTime = sleepTime
        baseline = sleepTime()
    }
    // Also checked by the worker before a write, even if the main run loop
    // has not yet delivered either workspace notification.
    var slept:Bool { abs(sleepTime() - baseline) >= 0.5 }
    var active:Bool { lock.withLock { valid } && !slept }
    func invalidate() { lock.withLock { valid = false } }
}

// A blocked Contacts or Accessibility call must not own the monitor forever.
// Allow one replacement, never an unbounded queue of abandoned calls.
struct DraftWork {
    private var started:TimeInterval?
    private var outstanding = Set<ObjectIdentifier>()
    var busy:Bool { started != nil }
    func stalled(at now:TimeInterval) -> Bool {
        guard let started else { return false }
        return now - started >= 4
    }
    mutating func begin(_ session:DraftSession, at now:TimeInterval) -> Bool {
        guard session.active, !busy, outstanding.count < 2,
              outstanding.insert(ObjectIdentifier(session)).inserted else { return false }
        started = now
        return true
    }
    mutating func reset() { started = nil }
    mutating func finish(_ session:DraftSession) -> Bool {
        guard outstanding.remove(ObjectIdentifier(session)) != nil, session.active else { return false }
        started = nil
        return true
    }
}

// Use an injectable notification center so tests can exercise sleep/wake and
// user session transitions without locking the Mac or touching any real app.
final class DraftLifecycle {
    private let center:NotificationCenter
    private var tokens:[NSObjectProtocol] = []
    private let desktopAvailable:()->Bool
    private let sleepTime:()->TimeInterval
    private let uptime:()->TimeInterval
    private var checkAt:TimeInterval = 0
    private var holdUntil:TimeInterval = 0
    private(set) var session:DraftSession
    private(set) var suspended:Bool
    var didReset:()->Void = {}

    init(center:NotificationCenter = NSWorkspace.shared.notificationCenter,
         desktopAvailable:@escaping ()->Bool = DraftDesktop.available,
         sleepTime:@escaping ()->TimeInterval = DraftDesktop.sleepTime,
         uptime:@escaping ()->TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.center = center
        self.desktopAvailable = desktopAvailable
        self.sleepTime = sleepTime
        self.uptime = uptime
        session = DraftSession(sleepTime:sleepTime)
        suspended = !desktopAvailable()
        if suspended { session.invalidate() }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            tokens.append(center.addObserver(forName:name,object:nil,queue:.main) { [weak self] note in
                guard let self else { return }
                // The screen can still look active while a sleep is starting.
                self.holdUntil = self.uptime() + 1
                self.reset(suspended:true)
            })
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            tokens.append(center.addObserver(forName:name,object:nil,queue:.main) { [weak self] note in
                guard let self else { return }
                self.reconnect()
            })
        }
    }

    // Run even when suspended or waiting for a worker. A matching wake or
    // session notification is useful for latency, never required for recovery.
    func reconcile(force:Bool = false) {
        let now = uptime()
        let slept = session.slept
        guard slept || (now >= holdUntil && (force || now >= checkAt)) else { return }
        checkAt = now + 1
        let available = desktopAvailable()
        guard slept || available == suspended else { return }
        Diagnostics.report("recovery",slept ? "sleep gap" : available ? "desktop active" : "desktop inactive")
        reset(suspended:!available)
    }

    func reconnect() {
        holdUntil = 0
        reset(suspended:!desktopAvailable())
    }

    private func reset(suspended:Bool) {
        session.invalidate()
        session = DraftSession(sleepTime:sleepTime)
        self.suspended = suspended
        if suspended { session.invalidate() }
        didReset()
    }
    deinit {
        session.invalidate()
        for token in tokens { center.removeObserver(token) }
    }
}
