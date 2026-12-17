import AppKit

// No system accessibility permission required. Use only synthetic data and a private text view.
func checkNativeIntegrations() {
    var passed = 0
    func check(_ condition:Bool, _ description:String) {
        guard condition else { fatalError("Native regression: "+description) }
        passed += 1
    }
    let messages = Client.messages, mail = Client.mail, slack = Client.slack
    let rules = NativeRules(), central = "America/Chicago", east = "America/New_York"
    let people = ["*|alex@example.com":east,slack.rawValue+"|alex smith":east,messages.rawValue+"|alex smith":east]
    check(messages.editor(role:"AXTextArea",label:"iMessage",subrole:""),"Messages body")
    check(messages.editor(role:"AXTextArea",label:"Text Message • RCS",subrole:""),"Messages RCS body")
    check(!messages.editor(role:"AXTextField",label:"Search messages",subrole:""),"search")
    check(!messages.editor(role:"AXTextField",label:"Message",subrole:"AXSecureTextField"),"secure")
    check(mail.editor(role:"AXWebArea",label:"Message body",subrole:""),"Mail body")
    check(!mail.editor(role:"AXTextField",label:"Subject",subrole:""),"Mail subject")
    check(slack.editor(role:"AXTextArea",label:"Message Alex Smith",subrole:""),"Slack composer")
    check(!slack.editor(role:"AXTextArea",label:"Message in thread",subrole:""),"Slack thread")
    check(messages.peer(title:"Alex Smith — Messages",hints:[]) == "alex smith","Messages title")
    check(messages.peer(title:"Messages",hints:["To: +1 212 555 0123"]) == "+1 212 555 0123","Messages header")
    check(messages.peer(title:"Alex and Pat",hints:[]) == nil,"group")
    check(messages.peer(title:"Messages",hints:[]) == nil,"unknown")
    check(mail.peer(title:"Hello",hints:[],mailTo:["Alex Smith <alex@example.com>"]) == "alex@example.com","Mail token")
    check(mail.peer(title:"Hello",hints:[],mailTo:["alex@example.com","pat@example.com"]) == nil,"multiple recipients")
    check(mail.peer(title:"Hello",hints:[],mailTo:["alex@example.com"],copied:true) == nil,"copied recipient")
    check(mail.peer(title:"Hello",hints:[],mailTo:["a@x.co,b@y.co"]) == nil,"combined recipients")
    check(slack.peer(title:"Alex Smith (DM) - Work - Slack",hints:["Message Alex Smith"]) == "alex smith","Slack DM")
    check(slack.peer(title:"Alex Smith (DM) - Work - Slack",hints:["Message Pat"]) == nil,"conflicting identity")
    check(slack.peer(title:"General (Channel)",hints:["Message #general"]) == nil,"public channel")
    check(slack.peer(title:"Slack",hints:["Message Alex Smith"]) == nil,"ambiguous Slack")
    check(rules.zone("alex smith",client:mail,saved:people,useArea:true) == nil,"scope")
    check(rules.zone("+1 (212) 555-0123",client:messages,saved:[:],useArea:true) == east,"area")
    check(rules.zone("+1 (212) 555-0123",client:messages,saved:[:],useArea:false) == nil,"area disabled")
    check(rules.zone("+1 (212) 555-0123",client:messages,saved:["*|+12125550123":central],useArea:true) == central,"override")
    check(rules.incoming("At 4pm?",from:east,to:central) == "3pm your time","incoming")
    check(rules.incoming("At 4pm ET?",from:nil,to:central) == "3pm your time","named sender zone")
    check(rules.incoming("At 4pm tomorrow?",from:east,to:central) == nil,"unknown historical reference date")
    for (client,peer) in [(messages,"Alex Smith"),(mail,"Alex@example.com"),(slack,"alex smith")] {
        let draft = "👋 Call at 7 tomorrow evening?"
        let target = rules.zone(peer,client:client,saved:people,useArea:true)!
        let change = rules.patch(draft,caret:draft.utf16.count,from:central,to:target)!
        let view = NSTextView(frame:NSRect(x:0,y:0,width:420,height:120))
        view.string = draft
        view.setTextColor(.systemBlue,range:NSRange(location:0,length:2))
        view.setSelectedRange(change.selection)
        view.insertText(change.replacement,replacementRange:change.selection)
        view.setSelectedRange(NSRange(location:change.caret,length:0))
        check(view.string == "👋 Call at 7pm my time (8pm your time) tomorrow evening?",client.name+" replacement")
        check(view.selectedRange().location == view.string.utf16.count,client.name+" caret")
        check(view.textStorage?.attribute(.foregroundColor,at:0,effectiveRange:nil) as? NSColor == NSColor.systemBlue,client.name+" style")
        check(rules.patch(view.string,caret:change.caret,from:central,to:east) == nil,client.name+" idempotence")
    }
    for text in ["Call tomorrow at 11","Call at 7pm ET","Meet at 7pm and 8pm","Hi\n> Call at 7pm","Hi\nOn Monday Pat wrote:\nCall at 7pm","Hi\n-- \nOffice at 7pm","📎\u{fffc} 7pm"] {
        check(rules.patch(text,caret:text.utf16.count,from:central,to:east) == nil,"ambiguous or protected text")
    }
    let reply = "Call at 7pm?\nOn Monday Pat wrote:\nCall at 3pm."
    check(rules.patch(reply,caret:12,from:central,to:east)?.updated == "Call at 7pm my time (8pm your time)?\nOn Monday Pat wrote:\nCall at 3pm.","preserve reply history")
    let outlook = Client.outlook, teams = Client.teams
    check(outlook.editor(role:"AXTextArea",label:"Message body",subrole:""),"Outlook compose")
    check(!outlook.editor(role:"AXTextField",label:"Subject",subrole:""),"Outlook subject")
    check(teams.editor(role:"AXTextArea",label:"Type a message",subrole:""),"Teams compose")
    check(!teams.editor(role:"AXTextArea",label:"Search",subrole:""),"Teams search")
    check(teams.peer(title:"Chat | Alex Smith | Microsoft Teams",hints:[]) == "Alex Smith","Teams DM")
    check(teams.peer(title:"General | Microsoft Teams",hints:[]) == nil,"Teams channel")
    check(outlook.peer(title:"",hints:[],mailTo:["unknown@example.com"]) == "unknown@example.com","Outlook token")
    for c in Client.allCases {
        let draft = "Call at 7pm?"
        check(rules.patch(draft,caret:draft.utf16.count,from:central,to:"")?.updated == "Call at 7pm Central time?",c.name+" sender fallback")
    }
    check(rules.patch("Call at 7 tomorrow?",caret:19,from:central,to:"")?.updated == "Call at 7 Central time tomorrow?","bare hour")
    let one = PersonDetails(names:["Alex Smith"],phones:["+12125550100"],emails:["alex@example.com"],cities:["Seattle"])
    let two = PersonDetails(names:["Alex Smith"],phones:["+12125550101"],emails:[],cities:[])
    func lookup(_ id:String, _ people:[PersonDetails], _ area:Bool = true) -> String? {
        People.zone(id:id,people:people,rules:rules,area:area)
    }
    check(lookup("Alex Smith",[one]) == "America/Los_Angeles","Apple postal city before area")
    check(lookup("Alex Smith",[one,two]) == nil,"name collision")
    check(lookup("Alex Smith",[two]) == east,"contact phone fallback")
    check(lookup("Alex Smith",[two],false) == nil,"contact estimates off")
    check(lookup("Alex@example.com",[one,two]) == "America/Los_Angeles","email match")
    check(lookup("Alex",[one]) == nil,"partial name")
    var slackDirectory = SlackIndex(workspace:"Acme")
    let window = "Alex Smith (DM) - Acme - Slack"
    slackDirectory.add(["tz":east,"profile":["display_name":"Alex Smith","real_name":"Alex Smith"]])
    check(slackDirectory.zone("alex smith",title:window) == east,"Slack user tz")
    check(slackDirectory.zone("alex smith",title:"Alex Smith (DM) - Other - Slack") == nil,"workspace boundary")
    slackDirectory.add(["tz":central,"real_name":"Alex Smith"])
    check(slackDirectory.zone("alex smith",title:window) == nil,"Slack duplicate names")
    check(Client.addressLabel("Mail.toField") == "to","Mail native To identifier")
    check(Client.addressLabel("Mail.ccField") == "cc","Mail native Cc identifier")
    check(Client.addressLabel("Mail.bccField") == "bcc","Mail native Bcc identifier")
    check(messages.editor(role:"AXTextField",label:"messageBodyField",subrole:""),"actual Messages ID")
    check(!messages.editor(role:"AXTextArea",label:"CKBalloonTextView",subrole:""),"no transcript edit")
    check(!mail.editor(role:"AXWebArea",label:"HTML content",subrole:""),"no generic HTML edits")
    let activeDM = "* Alex Smith (DM) - Acme - 1 new item - Slack"
    check(slack.peer(title:activeDM,hints:["Message to Alex Smith"]) == "alex smith","Slack unread and composer labels")
    var dir = SlackIndex(workspace:"Acme")
    dir.add(["tz":east,"real_name":"Alex Smith"])
    check(dir.zone("alex smith",title:activeDM) == east,"Slack unread workspace")
    let chip = "+1 (212) 555-0148, +12125550148"
    let number = MessageRecipient.parse(to:"To:\u{fffc}+1 (212) 555-0148",tokens:[chip])
    check(number == "+12125550148","Messages sibling chip")
    check(MessageRecipient.parse(to:"\u{fffc}",tokens:["Alex Smith, +12125550148"]) == number,"named To chip")
    check(MessageRecipient.parse(to:"To:\u{fffc}(212) 555‑0148",tokens:[]) == number,"formatted phone fallback")
    check(MessageRecipient.parse(to:"\u{fffc}\u{fffc}",tokens:[chip,chip]) == nil,"group chip")
    check(MessageRecipient.parse(to:"",tokens:[]) == nil,"blank draft")
    check(MessageRecipient.parse(to:"+14155550148",tokens:[chip]) == nil,"conflicting phone numbers")
    let person = PersonDetails(names:["Alex","Alex Smith"],phones:["+1 (212) 555‑0148"],emails:[],cities:[])
    let other = PersonDetails(names:["Alex","Alex Jones"],phones:["4155550148"],emails:[],cities:[])
    check(lookup("Alex",[person]) == east,"unique first name")
    check(lookup("Alex",[person,other]) == nil,"duplicate first name")
    let eastern = PersonDetails(names:["Sam Lee"],phones:["4155550148"],emails:[],cities:["Salem"],regions:["MA"])
    check(lookup("Sam Lee",[eastern]) == east,"postal state before number")
    check(People.regionZone("FL") == nil,"split states are ambiguous")
    check(rules.area("+1\u{a0}(212)\u{a0}555‑0148") == east,"contact Unicode separators")
    let call = "Can we call tomorrow at 7pm?"
    let resolved = rules.zone(number!,client:messages,saved:[:],useArea:true)!
    check(rules.patch(call,caret:call.utf16.count,from:central,to:resolved)?.updated == "Can we call tomorrow at 7pm my time (8pm your time)?","212 end to end")
    let question = "How does tomorrow at 2 work?"
    check(rules.patch(question,caret:question.utf16.count,from:central,to:resolved)?.updated ==
          "How does tomorrow at 2 my time (3 your time) work?","212 question with time between words")
    check(QuietPeriod.delay(question,client:messages) == 0,"complete scheduling question is immediate")
    check(rules.patch("Call at 7 tomorrow?",caret:19,from:central,to:resolved)?.updated == "Call at 7 my time (8 your time) tomorrow?","ambiguous meridiem with invariant offset")
    var fast = QuietPeriod()
    check(fast.ready(1,at:0,delay:QuietPeriod.delay(call,client:messages)),"immediate question")
    fast.attempted = 1; fast.edited = 2
    check(!fast.ready(2,at:0.1,delay:0) && !fast.ready(1,at:0.2,delay:0),"fast undo")
    check(QuietPeriod.delay("Call at 7",client:messages) > QuietPeriod.delay("Call at 7pm",client:messages),"unfinished number delay")
    check(QuietPeriod.delay(call,client:mail) == 0.55,"email delay unchanged")
    var q = QuietPeriod()
    check(!q.ready(1,at:0) && !q.ready(1,at:0.3) && q.ready(1,at:0.7),"typing pause")
    q.attempted = 1; q.edited = 2
    check(!q.ready(2,at:1) && !q.ready(2,at:2),"duplicate")
    check(!q.ready(1,at:3) && !q.ready(1,at:4),"undo")
    let short = "Does 7:30 work tomorrow?"
    check(rules.patch(short,caret:short.utf16.count,from:central,to:east)?.updated == "Does 7:30 my time (8:30 your time) work tomorrow?","short Messages question")
    check(rules.patch(short,caret:short.utf16.count,from:central,to:"")?.updated == "Does 7:30 Central time work tomorrow?","short question without peer")
    check(rules.patch(short,caret:short.utf16.count,from:central,to:central) == nil,"same-zone question")
    var retry = QuietPeriod()
    check(retry.ready(4,at:0,delay:0),"first try")
    retry.record(.retry,id:4,updated:5,at:0)
    check(!retry.ready(4,at:0.1,delay:0) && retry.ready(4,at:0.21,delay:0),"recover transient failure")
    retry.record(.retry,id:4,updated:5,at:0.22)
    check(!retry.ready(4,at:0.7,delay:0) && retry.ready(4,at:0.9,delay:0),"retry backs off")
    retry.record(.retry,id:4,updated:5,at:0.91)
    check(!retry.ready(4,at:5,delay:0),"bounded retries")
    check(retry.ready(6,at:6,delay:0),"independent next draft")
    retry.record(.verified,id:6,updated:7,at:6)
    check(!retry.ready(7,at:7,delay:0) && !retry.ready(6,at:8,delay:0),"undo protected after success")
    for result in [DraftEdit.unconfirmed,.unsupported] {
        var terminal = QuietPeriod()
        _ = terminal.ready(8,at:0,delay:0)
        terminal.record(result,id:8,updated:9,at:0)
        check(!terminal.ready(8,at:10,delay:0),"do not repeat unconfirmed or unsupported edits")
    }
    let center = NotificationCenter()
    var desktop = true, elapsed:TimeInterval = 0, slept:TimeInterval = 0
    let lifecycle = DraftLifecycle(center:center, desktopAvailable:{ desktop }, sleepTime:{ slept }, uptime:{ elapsed })
    var resets = 0
    lifecycle.didReset = { resets += 1 }
    for (sleep,wake) in [(NSWorkspace.willSleepNotification,NSWorkspace.didWakeNotification),
                         (NSWorkspace.screensDidSleepNotification,NSWorkspace.screensDidWakeNotification),
                         (NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.sessionDidBecomeActiveNotification)] {
        let stale = lifecycle.session
        center.post(name:sleep,object:nil)
        check(lifecycle.suspended && !lifecycle.session.active && !stale.active,"prevent stale edits during sleep")
        center.post(name:wake,object:nil)
        check(!lifecycle.suspended && lifecycle.session.active && !stale.active,"fresh session on wake")
    }
    check(resets == 6,"each workspace transition triggers a reset")
    let stale = lifecycle.session
    center.post(name:NSWorkspace.didWakeNotification,object:nil)
    check(!stale.active && lifecycle.session.active,"wake without sleep notification")
    desktop = false
    center.post(name:NSWorkspace.sessionDidResignActiveNotification,object:nil)
    center.post(name:NSWorkspace.screensDidWakeNotification,object:nil)
    check(lifecycle.suspended && !lifecycle.session.active,"do not resume for another user")
    desktop = true
    center.post(name:NSWorkspace.sessionDidBecomeActiveNotification,object:nil)
    check(!lifecycle.suspended && lifecycle.session.active,"resume for the original user")
    for sleep in [NSWorkspace.willSleepNotification,NSWorkspace.screensDidSleepNotification,
                  NSWorkspace.sessionDidResignActiveNotification] {
        let before = lifecycle.session
        center.post(name:sleep,object:nil)
        lifecycle.reconcile(force:true)
        check(lifecycle.suspended && !before.active,"ignore a stale foreground signal during sleep")
        desktop = false
        elapsed += 2
        lifecycle.reconcile()
        check(lifecycle.suspended,"no recovery into an inactive desktop")
        desktop = true
        elapsed += 2
        lifecycle.reconcile()
        check(!lifecycle.suspended && lifecycle.session.active && !before.active,"automatic recovery with no wake event")
    }
    center.post(name:NSWorkspace.screensDidSleepNotification,object:nil)
    desktop = false
    lifecycle.reconnect()
    check(lifecycle.suspended,"manual reconnect respects a locked desktop")
    desktop = true
    lifecycle.reconnect()
    check(!lifecycle.suspended && lifecycle.session.active,"manual reconnect clears stale suspension")
    let overnight = lifecycle.session
    slept += 3600
    check(!overnight.active,"worker blocks a pre-sleep write before the first timer callback")
    lifecycle.reconcile()
    check(!lifecycle.suspended && lifecycle.session.active && !overnight.active,"lost both notifications")
    let stable = lifecycle.session
    for _ in 0..<20 { elapsed += 0.25; lifecycle.reconcile() }
    check(stable === lifecycle.session,"stable polling preserves draft and undo state")
    desktop = false
    lifecycle.reconcile(force:true)
    check(lifecycle.suspended && !stable.active,"suspend from evidence without any sleep notification")
    desktop = true
    lifecycle.reconcile(force:true)
    check(lifecycle.session.active && !lifecycle.suspended,"foreground change recovers before the next timer")
    let sessionInfo:[String:Any] = [kCGSessionOnConsoleKey as String:true,kCGSessionLoginDoneKey as String:true,
                                   kCGSessionUserIDKey as String:getuid()]
    check(DraftDesktop.isCurrentUser(sessionInfo),"current console user")
    check(!DraftDesktop.isCurrentUser([:]),"missing session details")
    for (key,value) in [(kCGSessionOnConsoleKey as String,false as Any),(kCGSessionLoginDoneKey as String,false as Any),
                        (kCGSessionUserIDKey as String,getuid() &+ 1 as Any),("CGSSessionScreenIsLocked",true as Any)] {
        var invalid = sessionInfo
        invalid[key] = value
        check(!DraftDesktop.isCurrentUser(invalid),"inactive, locked or switched user")
    }
    var work = DraftWork()
    let slow = lifecycle.session
    check(work.begin(slow,at:0) && !work.begin(slow,at:1),"one worker at a time")
    check(!work.stalled(at:3.99) && work.stalled(at:4),"detect stalled request")
    lifecycle.reconnect(); work.reset()
    let newer = lifecycle.session
    check(work.begin(newer,at:5) && !work.finish(slow) && work.busy,"stale completions cannot release another worker")
    check(work.finish(newer) && !work.busy,"fresh work can complete")
    let blocked = lifecycle.session
    check(work.begin(blocked,at:6),"start blocked request")
    lifecycle.reconnect(); work.reset()
    let replacement = lifecycle.session
    check(work.begin(replacement,at:10),"allow one recovery worker")
    lifecycle.reconnect(); work.reset()
    check(!work.begin(lifecycle.session,at:14),"bound blocked requests")
    check(!work.finish(blocked) && work.begin(lifecycle.session,at:15),"resume when a blocked call returns")
    check(!work.finish(replacement) && work.finish(lifecycle.session),"ignore obsolete response")
    // Exercise the real main-run-loop timer and suspension guard. Supplying
    // no foreground app prevents any reads from a user's actual editors.
    var polls = 0
    let monitor = Automation(lifecycle:lifecycle, foreground:{ polls += 1; return nil })
    monitor.start()
    let beforeSleep = polls
    center.post(name:NSWorkspace.willSleepNotification,object:nil)
    elapsed += 2
    let deadline = Date().addingTimeInterval(2)
    while polls == beforeSleep && Date() < deadline {
        RunLoop.main.run(until:Date().addingTimeInterval(0.05))
    }
    check(polls > beforeSleep && lifecycle.session.active && !lifecycle.suspended,
          "timer resumes monitoring without activation, wake notification or manual intervention")
    withExtendedLifetime(monitor) {}
    print("PASS: \(passed) native adapter, recipient, draft, selection and timing checks")
}
