import AppKit
import CoreLocation
import JavaScriptCore
import ServiceManagement

func resource(_ name: String, _ ext: String) -> URL {
    Bundle.main.url(forResource: name, withExtension: ext)!
}

final class Converter: NSObject {
    let js = JSContext()!
    let field = NSTextField()
    let choice = NSPopUpButton()
    let direction = NSSegmentedControl(labels: ["Sending","Receiving"], trackingMode: .selectOne, target: nil, action: nil)
    let result = NSTextField(wrappingLabelWithString: "")
    weak var accept: NSButton?
    var home = ""
    var output = ""
    var observer: NSObjectProtocol?
    let zones = TimeZone.knownTimeZoneIdentifiers.sorted()
    override init() {
        super.init()
        js.evaluateScript(try! String(contentsOf: resource("engine","js"), encoding: .utf8))
        js.evaluateScript("function change(s,from,to,incoming){return Hourfold.convert(s,{from,to,incoming}).text}")
        choice.addItems(withTitles: zones.map { $0.replacingOccurrences(of: "_", with: " ") })
        direction.selectedSegment = 0
        for control: NSControl in [choice,direction] {
            control.target = self
            control.action = #selector(update)
        }
        field.placeholderString = "Can we call tomorrow at 7pm?"
        field.isAutomaticTextCompletionEnabled = false
        field.isEditable = true
        field.cell?.usesSingleLineMode = true
        result.isSelectable = true
        result.textColor = .secondaryLabelColor
        observer = NotificationCenter.default.addObserver(forName: NSControl.textDidChangeNotification, object: field, queue: .main) { [weak self] _ in self?.update() }
    }
    func convert(_ text: String,_ from: String,_ to: String,_ incoming: Bool) -> String {
        js.objectForKeyedSubscript("change")?.call(withArguments: [text,from,to,incoming])?.toString() ?? text
    }
    @objc func update() {
        guard choice.indexOfSelectedItem >= 0 else { return }
        let other = zones[choice.indexOfSelectedItem], incoming = direction.selectedSegment == 1
        let text = field.stringValue
        output = convert(text,incoming ? other : home,incoming ? home : other,incoming)
        let valid = !text.isEmpty && output != text && output != "undefined"
        accept?.isEnabled = valid
        result.stringValue = text.isEmpty ? "Enter a message to see both local times." : (valid ? output : "No change needed or time unclear.")
    }
    func show(_ zone: String) {
        home = zone
        let alert = NSAlert()
        alert.messageText = "Convert a message"
        alert.informativeText = "Your time zone is " + zone + ". Choose the other person’s time zone below."
        let box = NSView(frame: NSRect(x:0,y:0,width:390,height:200))
        let other = UserDefaults.standard.string(forKey:"other") ?? (zone == "America/New_York" ? "America/Chicago" : "America/New_York")
        choice.selectItem(at: zones.firstIndex(of: other) ?? 0)
        for (view, y, height) in [(direction as NSView,168,26),(choice,130,28),(field,89,30),(result,0,78)] {
            view.frame = NSRect(x:0,y:y,width:390,height:height)
            box.addSubview(view)
        }
        alert.accessoryView = box
        let accept = alert.addButton(withTitle:"Copy result")
        alert.addButton(withTitle:"Close")
        self.accept = accept
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps:true)
        update()
        if alert.runModal() == .alertFirstButtonReturn && accept.isEnabled {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(output, forType:.string)
        }
        self.accept = nil
        UserDefaults.standard.set(zones[choice.indexOfSelectedItem], forKey:"other")
        field.stringValue = ""
        output = ""
        result.stringValue = ""
        js.garbageCollectIfAvailable()
    }
}
extension JSContext {
    func garbageCollectIfAvailable() { JSGarbageCollect(jsGlobalContextRef) }
}

final class App: NSObject, NSApplicationDelegate, CLLocationManagerDelegate, NSMenuDelegate {
    let automation = Automation()
    let manager = CLLocationManager()
    let menu = NSMenu()
    let defaults = UserDefaults.standard
    let map = try? ZoneMap(resource("zones","bin"))
    lazy var item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    lazy var converter = Converter()
    var fix: (zone:String, date:Date)?
    var status = "Using Mac time zone"
    var timer: Timer?
    var tracking: Bool { defaults.bool(forKey:"tracking") }
    var zone: String {
        if tracking, let fix, Date().timeIntervalSince(fix.date) < 1200 { return fix.zone }
        return TimeZone.autoupdatingCurrent.identifier
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        item.button?.image = NSImage(systemSymbolName:"clock.arrow.2.circlepath", accessibilityDescription:"Hourfold") ?? NSImage(systemSymbolName:"clock", accessibilityDescription:"Hourfold")
        item.button?.image?.isTemplate = true
        item.button?.toolTip = "Hourfold"
        automation.home = { [weak self] in self?.zone ?? TimeZone.current.identifier }
        automation.display = { [weak self] label in
            guard let self else { return }
            self.item.length = label == nil ? NSStatusItem.squareLength : NSStatusItem.variableLength
            self.item.button?.imagePosition = label == nil ? .imageOnly : .imageLeading
            self.item.button?.title = label.map { " " + $0 } ?? ""
        }
        automation.start()
        SlackProfiles.shared.start()
        if CommandLine.arguments.contains("--request-access") && !AXIsProcessTrusted() {
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt:true] as CFDictionary)
        }
        if CommandLine.arguments.contains("--request-contacts") {
            People.requestIfNeeded()
        }
        item.menu = menu
        menu.delegate = self
        let editMenu = NSMenu(title:"Edit")
        let main = NSMenu()
        main.addItem(withTitle:"Edit", action:nil, keyEquivalent:"").submenu = editMenu
        for (title, action, key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            editMenu.addItem(withTitle:title, action:NSSelectorFromString(action), keyEquivalent:key)
        }
        NSApp.mainMenu = main
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.delegate = self
        NSWorkspace.shared.notificationCenter.addObserver(self, selector:#selector(refresh), name:NSWorkspace.didWakeNotification, object:nil)
        NotificationCenter.default.addObserver(self, selector:#selector(refresh), name:.NSSystemTimeZoneDidChange, object:nil)
        timer = Timer.scheduledTimer(withTimeInterval:600, repeats:true) { [weak self] _ in self?.refresh() }
        timer?.tolerance = 30
        refresh()
    }
    func applicationWillTerminate(_ note: Notification) { Bridge.clear() }
    func publish() {
        do { try Bridge.publish(zone) } catch { status = "Could not update Chrome" }
        item.button?.toolTip = "Hourfold · " + zone
    }
    @objc func refresh() {
        if !tracking { fallback("Following the Mac clock"); return }
        switch manager.authorizationStatus {
        case .notDetermined:
            status = "Waiting for location permission"
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            if fix == nil { status = "Finding your time zone…" }
            manager.requestLocation()
        default: fallback("Location unavailable · using Mac clock")
        }
        publish()
    }
    func fallback(_ reason: String) { fix = nil; status = reason; publish() }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { refresh() }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard tracking else { return }
        guard let point = locations.last, abs(point.timestamp.timeIntervalSinceNow) < 300,
              let name = map?.reliableZone(lat:point.coordinate.latitude,lon:point.coordinate.longitude,accuracy:point.horizontalAccuracy)
        else { fallback("Location uncertain · using Mac clock"); return }
        fix = (name,point.timestamp)
        status = "Location updated " + DateFormatter.localizedString(from: point.timestamp,dateStyle:.none,timeStyle:.short)
        publish()
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if tracking { fallback("No location fix · using Mac clock") }
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title:String,_ action:Selector? = nil,_ checked:Bool = false) {
            let row = menu.addItem(withTitle:title,action:action,keyEquivalent:"")
            row.target = self
            row.state = checked ? .on : .off
        }
        let format = DateFormatter()
        format.timeZone = TimeZone(identifier:zone)
        format.dateFormat = "h:mm a z"
        add("Hourfold    " + format.string(from:Date()))
        add(zone.replacingOccurrences(of:"_",with:" "))
        add(status)
        menu.addItem(.separator())
        automation.attach(menu)
        add("Convert a message…",#selector(convert))
        add("Use device location",#selector(toggle),tracking)
        if tracking {
            add("Refresh location",#selector(refresh))
            add("Location privacy settings…",#selector(privacy))
        }
        add(Bridge.paired ? "Disconnect Chrome" : "Connect Chrome…",#selector(pair))
        add("Open at login",#selector(login),SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add("Quit Hourfold",#selector(quit))
    }
    @objc func toggle() {
        defaults.set(!tracking,forKey:"tracking")
        if !tracking { manager.stopUpdatingLocation() }
        refresh()
    }
    @objc func convert() { converter.show(zone) }
    @objc func privacy() {
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
    }
    @objc func login() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { NSAlert(error:error).runModal() }
    }
    @objc func pair() {
        do {
            if Bridge.paired { try Bridge.fm.removeItem(at:Bridge.manifest); defaults.removeObject(forKey:"browserContacts"); Bridge.clear(); return }
            let alert = NSAlert()
            alert.messageText = "Connect the Chrome extension"
            alert.informativeText = "Paste the extension ID shown in Hourfold’s Chrome preferences. Only your current time zone is shared."
            let field = NSTextField(frame:NSRect(x:0,y:0,width:340,height:26))
            alert.accessoryView = field
            alert.window.initialFirstResponder = field
            alert.addButton(withTitle:"Connect")
            alert.addButton(withTitle:"Cancel")
            NSApp.activate(ignoringOtherApps:true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            try Bridge.pair(field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines))
            publish()
        } catch { NSAlert(error:error).runModal() }
    }
    @objc func quit() { NSApp.terminate(nil) }
}

if let arg = CommandLine.arguments.dropFirst().first, arg.hasPrefix("chrome-extension://") {
    Bridge.serve(origin:arg)
} else if CommandLine.arguments.contains("--accessibility-status") {
    print(AXIsProcessTrusted() ? "authorized" : "permission required")
} else if CommandLine.arguments.contains("--health") {
    let settings = UserDefaults.standard
    let drafts = (settings.object(forKey:"nativeEnabled") as? Bool) ?? true
    let messages = (settings.object(forKey:Client.messages.rawValue) as? Bool) ?? true
    let contacts = settings.bool(forKey:"useDirectory")
    print("accessibility=\(AXIsProcessTrusted()) contacts=\(People.allowed) lookup=\(contacts) drafts=\(drafts) messages=\(messages) login=\(SMAppService.mainApp.status == .enabled) desktop=\(DraftDesktop.available())")
} else if CommandLine.arguments.contains("--self-test") {
    let map = try! ZoneMap(resource("zones","bin"))
    for (lat,lon,expected) in [(41.878,-87.63,"America/Chicago"),(40.71,-74.006,"America/New_York"),(51.5,-0.12,"Europe/London"),(35.68,139.69,"Asia/Tokyo"),(-33.86,151.21,"Australia/Sydney")] {
        precondition(map.reliableZone(lat:lat,lon:lon,accuracy:1000) == expected, expected)
    }
    precondition(map.reliableZone(lat:0,lon:0,accuracy:1000) == nil)
    precondition(map.reliableZone(lat:41.878,lon:-87.63,accuracy:20000) == nil)
    _ = NSApplication.shared
    checkNativeIntegrations()
    let converter = Converter()
    precondition(converter.convert("Call at 7pm?", "America/Chicago", "America/New_York", false) == "Call at 7pm my time (8pm your time)?")
    precondition(converter.convert("Call at 7pm?", "America/New_York", "America/Chicago", true) == "Call at 7pm (6pm your time)?")
    print("PASS: offline map, low accuracy, open ocean, native outgoing and incoming")
} else {
    let app = NSApplication.shared
    let delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    app.run()
}
