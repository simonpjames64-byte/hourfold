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
    for text in ["Call tomorrow at 7","Call at 7pm ET","Meet at 7pm and 8pm","Hi\n> Call at 7pm","Hi\nOn Monday Pat wrote:\nCall at 7pm","Hi\n-- \nOffice at 7pm","📎\u{fffc} 7pm"] {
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
    var q = QuietPeriod()
    check(!q.ready(1,at:0) && !q.ready(1,at:0.3) && q.ready(1,at:0.7),"typing pause")
    q.attempted = 1; q.edited = 2
    check(!q.ready(2,at:1) && !q.ready(2,at:2),"duplicate")
    check(!q.ready(1,at:3) && !q.ready(1,at:4),"undo")
    print("PASS: \(passed) native adapter, recipient, draft, selection and timing checks")
}
