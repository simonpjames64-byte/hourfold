import AppKit

// A lookup or Accessibility request may return after the Mac has slept.
// Invalidate its permission to edit before replacing the worker that owns it.
final class DraftSession {
    private let lock = NSLock()
    private var valid = true
    var active:Bool { lock.withLock { valid } }
    func invalidate() { lock.withLock { valid = false } }
}

// Use an injectable notification center so tests can exercise sleep/wake and
// user session transitions without locking the Mac or touching any real app.
final class DraftLifecycle {
    private let center:NotificationCenter
    private var tokens:[NSObjectProtocol] = []
    private var sessionInactive = false
    private(set) var session = DraftSession()
    private(set) var suspended = false
    var didReset:()->Void = {}

    init(center:NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.center = center
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            tokens.append(center.addObserver(forName:name,object:nil,queue:.main) { [weak self] note in
                guard let self else { return }
                if note.name == NSWorkspace.sessionDidResignActiveNotification { self.sessionInactive = true }
                self.reset(suspended:true)
            })
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            tokens.append(center.addObserver(forName:name,object:nil,queue:.main) { [weak self] note in
                guard let self else { return }
                if note.name == NSWorkspace.sessionDidBecomeActiveNotification { self.sessionInactive = false }
                // A display can wake while a different macOS user is active.
                self.reset(suspended:self.sessionInactive)
            })
        }
    }

    func reset(suspended:Bool) {
        session.invalidate()
        session = DraftSession()
        self.suspended = suspended
        if suspended { session.invalidate() }
        didReset()
    }
    deinit {
        session.invalidate()
        for token in tokens { center.removeObserver(token) }
    }
}
