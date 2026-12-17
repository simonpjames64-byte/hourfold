import AppKit
import ApplicationServices

struct NativeState {
    var status:String
    var incoming:String? = nil
    var peer:String? = nil
    var client:Client? = nil
    var revisit:TimeInterval? = nil
    var decision = false
    var editing = false
}

private final class Observer {
    private lazy var rules = NativeRules()
    private var quiet = QuietPeriod()
    private var contextKey = ""
    private var retryAt: TimeInterval = 0
    private var retryID: Int?
    private var retryCaret:Int?
    private var previous = NativeState(status:"Ready")
    func reset() {
        quiet = QuietPeriod()
        previous = NativeState(status:"Ready")
        contextKey = ""
        retryID = nil
    }
    func tick(client:Client, pid:pid_t, home:String, prefs:UserDefaults, active:()->Bool) -> NativeState {
        var ready = NativeState(status:client.name + " · waiting for a draft",client:client)
        guard active(), let focus = NativeContext.focused(client,pid) else { reset(); Diagnostics.report("editor","unavailable"); return ready }
        let context = "\(pid):\(CFHash(focus.field.ref)):\(focus.title.hashValue):\(focus.hints.hashValue):\(home)"
        if contextKey != context { reset(); contextKey = context }
        let saved = prefs.dictionary(forKey:"nativePeople") as? [String:String] ?? [:]
        let area = prefs.bool(forKey:"nativeArea")
        let editable = focus.field.writable("AXSelectedText")
        let canSetRange = focus.field.writable("AXSelectedTextRange")
        let plain = focus.plainMessagesField
        Diagnostics.report("editor","recognized=\(focus.editor) replace=\(editable) range=\(canSetRange) plain=\(plain) selection=\(focus.field.selection != nil)")
        if focus.editor && editable && !canSetRange && !plain {
            return NativeState(status:client.name+" · editor lacks range editing",client:client)
        }
        guard focus.editor && (editable || plain) else {
            quiet = QuietPeriod()
            retryID = nil
            // Incoming previews are local and read-only. Skip unknown senders unless the text has an explicit zone.
            guard prefs.bool(forKey:"nativeReading"), ["AXStaticText","AXTextArea","AXWebArea","AXTextField"].contains(focus.role),
                  !focus.field.writable("AXValue"), !editable else { return ready }
            let highlighted = focus.field.read("AXSelectedText") as? String ?? ""
            let selection = highlighted.isEmpty && focus.role == "AXStaticText" ? focus.field.text("AXValue") : highlighted
            guard !selection.isEmpty, selection.utf16.count <= 1000 else {
                return focus.editor ? NativeState(status:client.name+" · editor is read-only",client:client) : ready
            }
            let person = (client == .mail || client == .outlook) ? nil : focus.recipient()
            let source = person.flatMap { rules.automaticZone($0,client:client,saved:saved,useArea:area,title:focus.title) }
            guard let label = rules.incoming(selection,from:source,to:home), focus.current() else { return ready }
            return NativeState(status:client.name + " · " + label,incoming:label,peer:person,client:client)
        }
        ready.editing = true
        guard let range = focus.field.selection, range.length == 0,
              let draft = focus.field.draftText, !draft.isEmpty, draft.utf16.count <= 12000,
              draft.contains(where:{$0.isNumber}) else {
            quiet = QuietPeriod()
            retryID = nil
            return ready
        }
        Diagnostics.report("read","draft available")
        var hasher = Hasher()
        hasher.combine(draft); hasher.combine(home); hasher.combine(saved); hasher.combine(area)
        let id = hasher.finalize()
        let now = ProcessInfo.processInfo.systemUptime
        let delay = QuietPeriod.delay(draft,client:client)
        guard quiet.ready(id,at:now,delay:delay) else {
            if quiet.attempted == id || quiet.edited == id { return previous }
            if client == .messages { ready.revisit = max(0.01,max(quiet.retryAfter,quiet.since + delay) - now) }
            return ready
        }
        // Address fields can settle later than the body. Retry slowly while text is unchanged.
        if retryID == id && retryCaret == range.location && now < retryAt { return previous }
        retryAt = now + 1.5
        retryID = id
        retryCaret = range.location
        guard active() else { return ready }
        let peer = focus.recipient()
        func state(_ s:String) -> NativeState {
            previous = NativeState(status:client.name+" · "+s,peer:peer,client:client,decision:true,editing:true)
            return previous
        }
        if plain && range.location != draft.utf16.count { return state("move the cursor to the end") }
        let target = peer.flatMap { rules.automaticZone($0,client:client,saved:saved,useArea:area,title:focus.title) } ?? ""
        Diagnostics.report("plan",target.isEmpty ? "sender" : "resolved")
        if !home.isEmpty && target == home { return state("same time zone") }
        guard let patch = rules.patch(draft,caret:range.location,from:home,to:target) else {
            if draft.matches(#"\b(my time|your time|central time|eastern time|pacific time|mountain time|[ECMP][DS]?T|GMT|UTC)\b"#) {
                return state("time zone already included")
            }
            return state("no single clear time · try 7pm")
        }
        guard active(), prefs.bool(forKey:"nativeEnabled"), prefs.bool(forKey:client.rawValue), AXIsProcessTrusted() else { return ready }
        let outcome = focus.apply(patch,draft:draft,original:range,peer:peer,active:active)
        var result = Hasher()
        result.combine(patch.updated); result.combine(home); result.combine(saved); result.combine(area)
        quiet.record(outcome,id:id,updated:result.finalize(),at:ProcessInfo.processInfo.systemUptime)
        switch outcome {
        case .verified:
            Diagnostics.report("edit","verified")
            return state(target.isEmpty ? "your zone added" : "both times added")
        case .unconfirmed:
            return state("check the draft · edit unconfirmed")
        case .unsupported:
            return state("unsupported draft format")
        case .retry:
            retryID = nil
            Diagnostics.report("edit","draft changed or write rejected")
            if quiet.attempted == id { return state("editor did not accept the change") }
            return ready
        }
    }
}

final class Automation: NSObject {
    private let prefs = UserDefaults.standard
    private let lifecycle:DraftLifecycle
    private let foreground:()->NSRunningApplication?
    private var worker = DispatchQueue(label:"com.hourfold.accessibility",qos:.userInitiated)
    private var observer = Observer()
    private var lastDecision:(status:String,time:TimeInterval)?
    private var timer:Timer?
    private var work = DraftWork()
    private var pending = false
    private var activity:NSObjectProtocol?
    private var revisit:DispatchWorkItem?
    private var notificationObserver:AXObserver?
    private var messagesPID:pid_t?
    private var reconnectAt:TimeInterval = 0
    init(lifecycle:DraftLifecycle = DraftLifecycle(),
         foreground:@escaping ()->NSRunningApplication? = { NSWorkspace.shared.frontmostApplication }) {
        self.lifecycle = lifecycle
        self.foreground = foreground
        super.init()
    }
    // Deliver only a wake-up on change. Read the focused field on the worker
    // after rechecking the foreground app. No keys or event contents are read.
    private func observeMessages(_ pid:pid_t?) {
        let now = ProcessInfo.processInfo.systemUptime
        if messagesPID == pid && (pid == nil || notificationObserver != nil || now < reconnectAt) { return }
        if let observer = notificationObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),.commonModes)
        }
        notificationObserver = nil
        messagesPID = pid
        guard let pid else { return }
        reconnectAt = now + 3
        var created:AXObserver?
        guard AXObserverCreate(pid,{ _,_,_,info in
            guard let info else { return }
            let automation = Unmanaged<Automation>.fromOpaque(info).takeUnretainedValue()
            if automation.work.busy { automation.pending = true }
            else { automation.poll() }
        },&created) == .success, let observer = created else { return }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.08)
        let info = Unmanaged.passUnretained(self).toOpaque()
        let value = AXObserverAddNotification(observer,app,kAXValueChangedNotification as CFString,info)
        Diagnostics.report("notifications",value == .success ? "enabled" : "polling")
        guard value == .success else { return }
        notificationObserver = observer
        CFRunLoopAddSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),.commonModes)
    }
    deinit {
        timer?.invalidate()
        revisit?.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        if let observer = notificationObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),.commonModes)
        }
    }
    // Keep draft checks responsive only in a recognized editor.
    // Release the activity on sleep, app switch, pause or lost permission.
    private func keepResponsive(_ needed:Bool) {
        if needed && activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options:.userInitiatedAllowingIdleSystemSleep,
                reason:"Update active message drafts")
        } else if !needed, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }
    @objc private func foregroundChanged() {
        keepResponsive(false)
        lifecycle.reconcile(force:true)
        if work.busy { pending = true }
        poll()
    }
    private func resetMonitoring() {
        revisit?.cancel()
        revisit = nil
        observeMessages(nil)
        keepResponsive(false)
        pending = false
        work.reset()
        // Do not wait behind an earlier system call. Old completions retain
        // their own observer and cannot change this session's state or draft.
        worker = DispatchQueue(label:"com.hourfold.accessibility",qos:.userInitiated)
        observer = Observer()
        lastDecision = nil
        update(NativeState(status:lifecycle.suspended ? "Waiting for the active desktop" : "Waiting for a supported app"))
        Diagnostics.report("monitor",lifecycle.suspended ? "suspended" : "resumed")
        // A reset may originate inside poll(). Never reenter it synchronously.
        if !lifecycle.suspended { schedule(0) }
    }
    @objc private func reconnect() {
        lifecycle.reconnect()
    }
    private func schedule(_ delay:Double) {
        revisit?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.poll() }
        revisit = item
        DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:item)
    }
    private var state = NativeState(status:"Waiting for a supported app")
    var home:()->String = { TimeZone.current.identifier }
    var display:(String?)->Void = { _ in }
    var enabled:Bool { prefs.bool(forKey:"nativeEnabled") }
    func start() {
        prefs.register(defaults:["nativeEnabled":true,"nativeReading":true,"nativeArea":true,
            Client.outlook.rawValue:true, Client.teams.rawValue:true, Client.mail.rawValue:true,Client.messages.rawValue:true,Client.slack.rawValue:true])
        lifecycle.didReset = { [weak self] in self?.resetMonitoring() }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(foregroundChanged),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        let heartbeat = Timer(timeInterval:0.25,repeats:true) { [weak self] _ in self?.poll() }
        heartbeat.tolerance = 0.04
        RunLoop.main.add(heartbeat,forMode:.common)
        timer = heartbeat
        Diagnostics.report("monitor",lifecycle.suspended ? "suspended" : "started")
        poll()
    }
    private func update(_ next:NativeState) {
        if state.incoming != next.incoming { display(next.incoming) }
        if next.decision { lastDecision = (next.status,ProcessInfo.processInfo.systemUptime) }
        state = next
    }
    private func poll() {
        lifecycle.reconcile()
        guard !lifecycle.suspended else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if work.stalled(at:now) {
            Diagnostics.report("recovery","worker timeout")
            lifecycle.reconnect()
            return
        }
        guard !work.busy else { return }
        revisit?.cancel()
        revisit = nil
        Diagnostics.health()
        let front = foreground()
        Diagnostics.report("active",Client(rawValue:front?.bundleIdentifier ?? "")?.name ?? "other")
        guard enabled, let app = front,
              let client = Client(rawValue:app.bundleIdentifier ?? ""), prefs.bool(forKey:client.rawValue),
              AXIsProcessTrusted() else {
            observeMessages(nil)
            keepResponsive(false)
            if state.client != nil {
                update(NativeState(status:"Waiting for a supported app"))
                worker.async { [observer] in observer.reset() }
            }
            return
        }
        observeMessages(client == .messages ? app.processIdentifier : nil)
        let pid = app.processIdentifier, zone = home(), session = lifecycle.session
        guard work.begin(session,at:now) else {
            keepResponsive(false)
            update(NativeState(status:"Waiting for the editor to respond",client:client))
            return
        }
        worker.async { [observer] in
            let next = autoreleasepool {
                observer.tick(client:client,pid:pid,home:zone,prefs:self.prefs,active:{ session.active })
            }
            DispatchQueue.main.async {
                guard self.work.finish(session) else { return }
                if self.enabled && self.prefs.bool(forKey:client.rawValue) && self.foreground()?.processIdentifier == pid {
                    self.keepResponsive(next.editing)
                    self.update(next)
                    // Fallback for Messages versions that omit value notifications.
                    if client == .messages { self.schedule(min(0.10,next.revisit ?? 0.10)) }
                } else { self.keepResponsive(false) }
                if self.pending { self.pending = false; self.poll() }
            }
        }
    }
    func attach(_ parent:NSMenu) {
        let menu = NSMenu()
        func row(_ title:String, _ action:Selector?, _ key:String? = nil) {
            let r = menu.addItem(withTitle:title,action:action,keyEquivalent:"")
            r.target = self
            if let k = key { r.representedObject = k; r.state = prefs.bool(forKey:k) ? .on : .off }
        }
        let trusted = AXIsProcessTrusted()
        let title = !enabled ? "Automatic drafts · paused" : trusted ? "Automatic drafts" : "Automatic drafts · setup required"
        let root = parent.addItem(withTitle:title,action:nil,keyEquivalent:"")
        root.submenu = menu
        row("Enable automatic drafts",#selector(toggle(_:)),"nativeEnabled")
        if !trusted { row("Allow Accessibility…",#selector(authorize)) }
        else {
            row(enabled ? (lifecycle.suspended ? "Waiting for the active desktop" : state.status) : "Paused",nil)
            if enabled, let last = lastDecision, last.status != state.status,
               ProcessInfo.processInfo.systemUptime - last.time < 120 {
                row("Last check · " + last.status,nil)
            }
            if enabled { row("Reconnect draft monitoring",#selector(reconnect)) }
        }
        menu.addItem(.separator())
        for c in Client.allCases { row(c.name,#selector(toggle(_:)),c.rawValue) }
        menu.addItem(.separator())
        row(People.allowed ? "Look up Apple Contacts" : "Allow Apple Contacts…", #selector(contacts), People.allowed ? "useDirectory" : nil)
        if People.allowed && prefs.bool(forKey:"useDirectory") && Bridge.paired {
            row("Look up paired Chrome recipients",#selector(toggle(_:)),"browserContacts")
        }
        row(SlackProfiles.shared.status, #selector(slackProfiles))
        row("Estimate from phone area codes",#selector(toggle(_:)),"nativeArea")
        row("Show focused incoming times",#selector(toggle(_:)),"nativeReading")
        menu.addItem(.separator())
        row("Save a person’s time zone…",#selector(save))
        let saved = prefs.dictionary(forKey:"nativePeople") as? [String:String] ?? [:]
        if !saved.isEmpty {
            let list = NSMenu()
            let item = menu.addItem(withTitle:"Forget a person",action:nil,keyEquivalent:"")
            item.submenu = list
            for k in saved.keys.sorted() {
                let pieces = k.split(separator:"|",maxSplits:1)
                guard pieces.count == 2 else { continue }
                let app = Client(rawValue:String(pieces[0]))?.name ?? "All apps"
                let r = list.addItem(withTitle:"\(app) · \(pieces[1]) · \(saved[k]!)",action:#selector(forget(_:)),keyEquivalent:"")
                r.target = self; r.representedObject = k
            }
        }
    }
    @objc func contacts() { People.request() }
    @objc func slackProfiles() { SlackProfiles.shared.configure() }
    @objc func authorize() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key:true] as CFDictionary)
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func toggle(_ sender:NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        prefs.set(!prefs.bool(forKey:key),forKey:key)
        reconnect()
    }
    @objc func forget(_ sender:NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        var saved = prefs.dictionary(forKey:"nativePeople") as? [String:String] ?? [:]
        saved.removeValue(forKey:key)
        prefs.set(saved,forKey:"nativePeople")
    }
    @objc func save() {
        let alert = NSAlert()
        alert.messageText = "Remember a time zone"
        alert.informativeText = "Use the exact email, phone number or unique name shown in the conversation. Avoid shared names. Saved only on this Mac."
        let view = NSView(frame:NSRect(x:0,y:0,width:390,height:112))
        let who = NSTextField(frame:NSRect(x:0,y:43,width:390,height:24))
        who.placeholderString = "Contact name, phone or email"
        who.stringValue = state.peer ?? ""
        let app = NSPopUpButton(frame:NSRect(x:0,y:80,width:390,height:26))
        app.addItems(withTitles:Client.allCases.map{$0.name} + ["All apps (email or phone)"])
        if let active = state.client { app.selectItem(withTitle:active.name) }
        let zone = NSPopUpButton(frame:NSRect(x:0,y:4,width:390,height:26))
        let zones = TimeZone.knownTimeZoneIdentifiers.sorted()
        zone.addItems(withTitles:zones.map{$0.replacingOccurrences(of:"_",with:" ")})
        zone.selectItem(at:zones.firstIndex(of:"America/New_York") ?? 0)
        for control in [app as NSView,who,zone] { view.addSubview(control) }
        alert.accessoryView = view
        alert.window.initialFirstResponder = who
        alert.addButton(withTitle:"Save")
        alert.addButton(withTitle:"Cancel")
        NSApp.activate(ignoringOtherApps:true)
        while alert.runModal() == .alertFirstButtonReturn {
            let i = app.indexOfSelectedItem
            let scope = i == Client.allCases.count ? "*" : Client.allCases[i].rawValue
            let id = NativeRules().key(who.stringValue)
            guard Client.single(id) != nil, !id.contains("|"),
                  scope != "*" || id.matches(#"^(?:\+\d{8,15}|[^ @]+@[^ @]+\.[^ @]+)$"#) else {
                alert.informativeText = "Enter a single contact. For a display name, choose one app."
                continue
            }
            var saved = prefs.dictionary(forKey:"nativePeople") as? [String:String] ?? [:]
            saved[scope+"|"+id] = zones[zone.indexOfSelectedItem]
            prefs.set(saved,forKey:"nativePeople")
            break
        }
    }
}
