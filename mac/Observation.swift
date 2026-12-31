import AppKit
import Carbon.HIToolbox
import CoreGraphics

struct Picked {
    let id: String
    let label: String
    let bundle: String
}
let choices: [Picked] = [
    Picked(id:"safari",label:"Safari",bundle:"com.apple.Safari"),
    Picked(id:"chrome",label:"Chrome",bundle:"com.google.Chrome"),
    Picked(id:"notes",label:"备忘录",bundle:"com.apple.Notes"),
    Picked(id:"codex",label:"Codex",bundle:"com.openai.codex"),
    Picked(id:"claude",label:"Claude",bundle:"com.anthropic.claudefordesktop"),
    Picked(id:"qoder",label:"Qoder",bundle:"com.qoder.app"),
    Picked(id:"workbuddy",label:"WorkBuddy",bundle:"com.tencent.workbuddy.mac"),
    Picked(id:"notion",label:"Notion",bundle:"notion.id"),
    Picked(id:"code",label:"VS Code",bundle:"com.microsoft.VSCode"),
    Picked(id:"feishu",label:"飞书",bundle:"com.electron.lark"),
    Picked(id:"slack",label:"Slack",bundle:"com.tinyspeck.slackmacgap"),
    Picked(id:"figma",label:"Figma",bundle:"com.figma.Desktop"),
    Picked(id:"word",label:"Word",bundle:"com.microsoft.Word")
]
final class Observation {
    private(set) var lease: Int
    let until: TimeInterval
    private(set) var selected: [Picked]
    let all:Bool
    private var serial=0
    private var announced=Set<String>()
    private var clicks=ActivityWindow(),scrolls=ActivityWindow()
    let folder: Bool
    let windows:Bool
    private var frontWindow=ForegroundWindowActivity()
    let keyboard: Bool
    let changes: Bool
    private(set) var client: String
    let emit: (Map)->Void
    let expire: (String)->Void
    var calls=0
    var paused=false
    var closed=false
    var beat=ProcessInfo.processInfo.systemUptime
    var clock: TimeInterval{ProcessInfo.processInfo.systemUptime}
    private var attached=[NSObjectProtocol]()
    private var focus=""
    private var pid: pid_t?
    private var recent=[(Picked,pid_t)]()
    var pairCandidates:[(String,pid_t)]{
        guard all,windows,!paused,!closed,recent.count==2 else{return []}
        #if INSTINCT_TEST
        return []
        #else
        guard recent.allSatisfy({NSRunningApplication(processIdentifier:$0.1)?.bundleIdentifier==$0.0.bundle}) else{return []}
        return recent.map{($0.0.label,$0.1)}
        #endif
    }
    private var window=ActivityWindow()
    private var timer: Timer?
    private var loaded=false
    private var changeMarker:Int?
    private var tickAt:TimeInterval=0
    init?(config:Map,registry:[Picked],emit:@escaping (Map)->Void,expire:@escaping (String)->Void){
        guard let id=config["lease"] as? Int,id>0,let mins=config["minutes"] as? Int,[5,15,30].contains(mins),
              let ids=config["ids"] as? [String],!ids.isEmpty || config["folder"] as? Bool==true || config["all"] as? Bool==true,ids.count<=6,Set(ids).count==ids.count,
              let keys=config["keyboard"] as? Bool,let changeFlag=config["changes"] as? Bool,
              let cli=config["client"] as? String,Clients.ids.contains(cli) else{return nil}
        all=config["all"] as? Bool==true
        windows=all && config["windows"] as? Bool==true
        guard !all || (ids.isEmpty && config["folder"] as? Bool != true && config["input"] as? Bool != true) else{return nil}
        selected=registry.filter{ids.contains($0.id)}
        guard selected.count==ids.count else{return nil}
        self.lease=id;until=ProcessInfo.processInfo.systemUptime+Double(mins)*60
        folder=config["folder"] as? Bool ?? false
        keyboard=keys;changes=changeFlag;client=cli;self.emit=emit;self.expire=expire
    }
    func reassign(_ id:String,lease next:Int)->Bool{
        guard !closed,clock<until,Clients.ids.contains(id),id != client,next>lease,calls<3 else{return false}
        detach();if all{selected=[];announced=[]};client=id;lease=next;beat=clock
        if !paused{attach()}
        return true
    }
    func approve(_ data:Map,_ name:String)->Bool{
        guard !closed,!paused,clock<until,clock-beat<5,calls<3,name==client,
              Set(data.keys)==["foreground","apps"],
              let rows=data["apps"] as? [Map],!rows.isEmpty || folder,rows.count<=selected.count,rows.count<=20,
              let route=data["foreground"] as? [String],route.count<=12 else{return false}
        var names=Set<String>()
        for r in rows {
            var fields:Set<String>=["name","opens","exits","visits"]
            if all{
                fields.insert("seconds")
                if r["windowActions"] != nil{
                    guard windows,let ops=r["windowActions"] as? [String],(1...3).contains(ops.count),
                          Set(ops).count==ops.count,Set(ops).isSubset(of:["switchWindow","moveWindow","resizeWindow"]) else{return false}
                    fields.insert("windowActions")
                }
                guard let d=r["seconds"] as? Int,(0...1800).contains(d) else{return false}
                if keyboard{
                    for k in ["click","scroll"]{
                        fields.insert(k);guard ["active","quiet","unknown"].contains(r[k] as? String ?? "") else{return false}
                    }
                }
            }
            if changes{fields.insert("changes");guard let value=r["changes"] as? Int,(0...100000).contains(value) else{return false}}
            guard Set(r.keys)==(keyboard ? fields.union(["keyboard"]) : fields),
                  let label=r["name"] as? String,selected.contains(where:{$0.label==label}),names.insert(label).inserted,
                  ["opens","exits","visits"].allSatisfy({key in
                    if let v=r[key] as? Int{return (0...100000).contains(v)}
                    return false
                  }) else{return false}
            if keyboard,!["active","quiet","unknown"].contains(r["keyboard"] as? String ?? ""){return false}
        }
        guard route.allSatisfy({names.contains($0)}) else{return false}
        calls+=1;return true
    }
    func start(){
        guard !closed,!loaded else{return}
        loaded=true;attach()
        let t=Timer(timeInterval:0.25,repeats:true){[weak self] _ in self?.step()}
        RunLoop.main.add(t,forMode:.common);timer=t
    }
    func pause(_ enabled:Bool){
        guard !closed,enabled != paused else{return}
        paused=enabled
        if paused{detach();if all{selected=[];announced=[]}}else{attach()}
    }
    func finish(){
        closed=true;timer?.invalidate();timer=nil
        detach();client="";selected=[];announced=[]
    }
    // Only public application display names, never a document, process path or window title.
    func register(bundle:String,label:String)->String{
        guard all,!closed,!paused,!bundle.isEmpty,bundle != Bundle.main.bundleIdentifier,
          !matches(bundle+" "+label,#"(?i)(1password|bitwarden|authenticator|keychain|keypass|keepass|lastpass|dashlane|proton[ .-]?pass|passwords|securityagent|密码|钥匙串|身份验证)"#) else{return ""}
        if let found=selected.first(where:{$0.bundle==bundle}){return found.id}
        guard selected.count<512 else{return ""}
        let clean=label.trimmingCharacters(in:.whitespacesAndNewlines)
        let safe=clean.utf16.count<=40 && matches(clean,#"^[\p{L}\p{N} ._()+\-]+$"#)
             && !matches(clean,#"\d{7}|[a-zA-Z0-9_-]{25,}|(?i)https?|sudo|powershell|token|secret"#)
        let display=safe ? clean:"其他应用 "+String(serial+1)
        if let found=selected.first(where:{$0.label==display}){return found.id}
        serial+=1
        let id="app"+String(serial)
        selected.append(Picked(id:id,label:display,bundle:bundle))
        return id
    }
    private func invalidate(){frontWindow.reset();window.invalidate();clicks.invalidate();scrolls.invalidate()}
    private func send(_ op:String,_ id:String,_ active:Bool?=nil){
        guard !closed,!paused,clock<=until,clock-beat<=5 else{return}
        if all,!id.isEmpty,!announced.contains(id){
            guard let item=selected.first(where:{$0.id==id}) else{return}
            emit(["type":"app","lease":lease,"id":id,"label":item.label]);announced.insert(id)
        }
        var info:Map=["op":op,"id":id]
        if let active=active{info["active"]=active}
        emit(["type":"activity","lease":lease,"event":info])
    }
    private func setFront(_ id:String,_ process:pid_t?){
        let p=id.isEmpty ? nil : process
        if focus != id || p != pid {
            if all,windows,let pid=p,let item=selected.first(where:{$0.id==id}){
                recent.removeAll{$0.0.id==id};recent.append((item,pid))
                if recent.count>2{recent.removeFirst()}
            }else{recent=[]}
            focus=id;pid=p;invalidate();changeMarker=nil;send("focus",id)
        }
    }
    private func detach(){
        let center=NSWorkspace.shared.notificationCenter
        for token in attached {center.removeObserver(token)}
        attached=[];recent=[];invalidate();focus="";pid=nil;changeMarker=nil
    }
    #if INSTINCT_TEST
    // The integration build is disconnected from the entire system event source.
    private var testTime:TimeInterval=0
    private var testStep=0
    private func attach(){
        testTime=clock;testStep=0
        if all{
            _=register(bundle:"app.example.browser",label:"Chrome")
            _=register(bundle:"app.example.memo",label:"备忘录")
        }
    }
    private func sample(){
        guard selected.count>=2 else{return}
        let a=selected[0].id,b=selected[1].id
        if CommandLine.arguments.contains("--work"){
            // A timed, entirely synthetic reading / note-taking sequence for integration testing.
            if testStep==0{send("open",a);send("open",b);setFront(a,4);testStep=1;return}
            let elapsed=clock-testTime
            let index=testStep-1
            let app=(index/2)%2==0 ? a:b
            if index%2==0 && elapsed>=Double(index/2)*18+15.3{
                if keyboard{send("period",app,app==b);send("click",app,true);send("scroll",app,app==a)}
                if app==a && changes{send("change",a)}
                testStep+=1
            }else if index%2==1 && elapsed>=Double((index+1)/2)*18{
                if app==a{setFront(b,5)}else{setFront(a,4)}
                testStep+=1
            }
            return
        }
        if testStep==0{send("open",a);send("open",b);setFront(a,4);testStep=1}
        if testStep<=8 && clock-testTime>Double(testStep)*0.38 {
            if testStep%2==1{if changes{send("change",a)};setFront(b,5)}else{setFront(a,4)}
            testStep+=1
        }
        if clock-testTime>18.55 && testStep==9{if keyboard{send("period",a,true);if all{send("click",a,true);send("scroll",a,true)}};testStep+=1}
    }
    #else
    private func id(_ app:NSRunningApplication?)->String{
        guard let app=app,let bundle=app.bundleIdentifier else{return ""}
        if all{
            #if INSTINCT_DISPOSABLE_TEST
            guard bundle.hasPrefix("app.instinct.disposable.") else{return ""}
            #endif
            guard app.activationPolicy == .regular || selected.contains(where:{$0.bundle==bundle}) else{return ""}
            return register(bundle:bundle,label:choices.first(where:{$0.bundle==bundle})?.label ?? app.localizedName ?? "")
        }
        return selected.first{$0.bundle==bundle}?.id ?? ""
    }
    private func watch(_ name:Notification.Name,_ action:@escaping(NSRunningApplication?)->Void){
        let center=NSWorkspace.shared.notificationCenter
        attached.append(center.addObserver(forName:name,object:nil,queue:.main){note in
            action(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
        })
    }
    private func attach(){
        guard all || !selected.isEmpty else{return}
        for (name,op) in [(NSWorkspace.didLaunchApplicationNotification,"open"),(NSWorkspace.didTerminateApplicationNotification,"exit")]{
            watch(name){[weak self] app in
                guard let s=self,!s.paused,!s.closed else{return}
                let id=s.id(app)
                if !id.isEmpty{s.send(op,id)}
                if op=="exit" && id==s.focus {s.invalidate()}
            }
        }
        watch(NSWorkspace.didDeactivateApplicationNotification){[weak self] _ in self?.invalidate()}
        watch(NSWorkspace.didActivateApplicationNotification){[weak self] app in
            guard let s=self,!s.paused,!s.closed else{return}
            s.invalidate();s.setFront(s.id(app),app?.processIdentifier)
        }
        sample()
    }
    private func sample(){
        guard all || !selected.isEmpty else{return}
        let front=NSWorkspace.shared.frontmostApplication
        setFront(id(front),front?.processIdentifier)
        if IsSecureEventInputEnabled(){changeMarker=nil;invalidate();return}
        if windows,!focus.isEmpty,let id=pid{
            let actions=frontWindow.sample(id,at:clock)
            if NSWorkspace.shared.frontmostApplication?.processIdentifier != id || IsSecureEventInputEnabled(){invalidate();changeMarker=nil;return}
            for action in actions{send(action,focus)}
        }
        if changes && !focus.isEmpty{
            let v=NSPasteboard.general.changeCount
            if let old=changeMarker,old != v{send("change",focus)}
            changeMarker=v
        }else{changeMarker=nil}
        if keyboard && !focus.isEmpty {
            let active=window.check(at:clock,eligible:!IsSecureEventInputEnabled()){
                CGEventSource.counterForEventType(.combinedSessionState,eventType:.keyDown)
            }
            if let active=active{send("period",focus,active)}
            if all{
                let allowed = !IsSecureEventInputEnabled()
                if let v=clicks.check(at:clock,eligible:allowed,total:{
                    CGEventSource.counterForEventType(.combinedSessionState,eventType:.leftMouseDown)
                    &+ CGEventSource.counterForEventType(.combinedSessionState,eventType:.rightMouseDown)
                    &+ CGEventSource.counterForEventType(.combinedSessionState,eventType:.otherMouseDown)
                }){send("click",focus,v)}
                if let v=scrolls.check(at:clock,eligible:allowed,total:{
                    CGEventSource.counterForEventType(.combinedSessionState,eventType:.scrollWheel)
                }){send("scroll",focus,v)}
            }
        }
    }
    #endif
    private func step(){
        guard !closed else{return}
        if clock-beat>5 {finish();expire("heartbeat");return}
        if clock>=until {finish();expire("renew");return}
        if clock-tickAt>=0.96 {
            tickAt=clock
            emit(["type":"tick","lease":lease])
        }
        if paused{return}
        #if !INSTINCT_TEST && !INSTINCT_DISPOSABLE_TEST
        if CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:CGEventType(rawValue:UInt32.max)!)>=90{
            finish();expire("idle");return
        }
        #endif
        sample()
    }
}
