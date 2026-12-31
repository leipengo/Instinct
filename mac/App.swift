import AppKit
import WebKit

final class CardView: WKWebView {
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
}
final class Bubble: NSPanel {
    override var canBecomeKey:Bool {true}
    override var canBecomeMain:Bool {true}
}

@main final class Companion: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate, NSWindowDelegate {
    static func main() {
        signal(SIGPIPE,SIG_IGN)
        let app=NSApplication.shared
        let delegate=Companion()
        app.delegate=delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate){app.run()}
    }
    var panel:Bubble!
    var view:WKWebView!
    private var tray:NSStatusItem!
    private var clients:Clients!
    private var selected="codex"
    private var resource=""
    private var firstLoad=true
    private var ready=false
    private var scene="choose"
    private let resident=Resident()
    private var unlocked:Bool {resident.unlocked}
    private var now:Double {ProcessInfo.processInfo.systemUptime}
    private var pulse:Timer?
    private var undoPair:WindowPair?
    private var undoUntil=0.0
    private var notice=""
    private var loaded=false
    private var priorInstances=[NSRunningApplication]()
    private var previousRunning:Bool{!priorInstances.isEmpty}
    private var busySince=0.0
    private var lastSize=0
    private var away:Bool{
        #if INSTINCT_TEST
        return false
        #else
        guard let anyEvent=CGEventType(rawValue:UInt32.max) else{return true}
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:anyEvent)>=90
        #endif
    }
    private var waiting:ClientCall?
    private var observation:Observation?
    private var probing:ClientCall?
    private var pair:WindowPair?
    private var grant:Grant?
    private var receipt:Receipt?
    private var outputHome:URL {
        #if INSTINCT_TEST
        return URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        #else
        return FileManager.default.homeDirectoryForCurrentUser
        #endif
    }
    func applicationDidFinishLaunching(_ notification: Notification){
        guard let id=Bundle.main.bundleIdentifier else{NSApp.terminate(nil);return}
        // An older release may still be running from a mounted disk image.
        // Show the new preview without taking over its session or running two observers.
        let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
        for other in NSRunningApplication.runningApplications(withBundleIdentifier:id) where other.processIdentifier != ProcessInfo.processInfo.processIdentifier && !other.isTerminated {
            guard let url=other.bundleURL,let value=Bundle(url:url)?.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String,
                  value.compare(version,options:.numeric) == .orderedAscending else{
                other.activate(options:[]);NSApp.terminate(nil);return
            }
            priorInstances.append(other)
        }
        do{
            clients=try Clients(Data(contentsOf:Bundle.main.url(forResource:"clients",withExtension:"json")!))
            resource=try String(contentsOf:Bundle.main.url(forResource:"card",withExtension:"html")!,encoding:.utf8)
        }catch{NSApp.terminate(nil);return}
        #if !INSTINCT_TEST
        if let v=UserDefaults.standard.string(forKey:"client"),Clients.ids.contains(v){selected=v}
        #endif
        installTray()
        #if INSTINCT_TEST
        tray.isVisible=false
        #endif
        attachLifecycle()
        let timer=Timer(timeInterval:1,repeats:true){[weak self] _ in self?.tick()}
        RunLoop.main.add(timer,forMode:.common);pulse=timer
        buildPanel()
        view.loadHTMLString(resource,baseURL:nil)
        #if INSTINCT_TEST
        exercise(self)
        #endif
    }
    private func inventory()->Map {
        #if INSTINCT_TEST
        return Clients.ids.reduce(into:Map()){$0[$1]=["cli":true,"open":true]}
        #else
        return clients.inventory()
        #endif
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{
        if ready && unlocked{reveal()};return false
    }
    private func attachLifecycle(){
        let center=NSWorkspace.shared.notificationCenter
        for e in [NSWorkspace.willSleepNotification,NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification]{
            center.addObserver(self,selector:#selector(lockScreen),name:e,object:nil)
        }
        for e in [NSWorkspace.didWakeNotification,NSWorkspace.screensDidWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification]{
            center.addObserver(self,selector:#selector(unlockScreen),name:e,object:nil)
        }
        let d=DistributedNotificationCenter.default()
        d.addObserver(self,selector:#selector(lockScreen),name:.init("com.apple.screenIsLocked"),object:nil)
        d.addObserver(self,selector:#selector(unlockScreen),name:.init("com.apple.screenIsUnlocked"),object:nil)
    }
    private func reason(_ n:Notification)->String{
        switch n.name{
        case NSWorkspace.willSleepNotification,NSWorkspace.didWakeNotification:return "power"
        case NSWorkspace.screensDidSleepNotification,NSWorkspace.screensDidWakeNotification:return "display"
        case NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.sessionDidBecomeActiveNotification:return "session"
        default:return "lock"
        }
    }
    @objc private func lockScreen(_ n:Notification){system(reason(n),true)}
    @objc private func unlockScreen(_ n:Notification){system(reason(n),false)}
    private func system(_ key:String,_ block:Bool){
        guard resident.block(key,block) else{return}
        panel?.orderOut(nil)
        if block{
            if scene=="switching"{resident.pause(true)}
            notice="";undoPair=nil;receipt=nil
        }
        if resident.enabled {
            if !block{resident.away(away)}
            cycle()
        }else{reset()}
    }
    func applicationWillTerminate(_ note:Notification){
        pulse?.invalidate();clearWork();resident.end()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }
    private func installTray(){
        tray=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        let image=NSImage(named:"trayTemplate")
        image?.size=NSSize(width:19,height:19);image?.isTemplate=true
        tray.button?.image=image;tray.button?.imagePosition = .imageLeading
        refresh()
        let main=NSMenu(),app=NSMenu(),root=NSMenuItem()
        root.submenu=app;main.addItem(root)
        app.addItem(withTitle:"退出 Instinct",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=main
    }
    private func refresh(){
        let label:[String:String]=["watch":" 已开启","paused":" 已暂停","offer":" 有建议","busy":" 处理中","away":" 已暂歇","switching":" 连接中"]
        tray.button?.title=previousRunning ? " 新版":label[scene] ?? ""
        tray.button?.toolTip="Instinct"+(label[scene] ?? " · 开始使用")
        let menu=NSMenu()
        func add(_ text:String,_ action:Selector){
            let item=NSMenuItem(title:text,action:action,keyEquivalent:"")
            item.target=self;menu.addItem(item)
        }
        add(scene=="choose" ? "开始使用" : "显示当前状态",#selector(reveal))
        if scene=="busy"{add("停止这次",#selector(cancelOnce))}
        if scene=="offer"{add("这次不用",#selector(pass))}
        if resident.enabled && scene != "switching"{add(resident.manual ? "继续":"暂停",#selector(toggle))}
        if undoPair != nil{add("恢复窗口原位",#selector(undo))}
        if receipt != nil{add("查看上次的文件",#selector(findFile))}
        if resident.enabled{add("结束常驻",#selector(resetFromMenu))}
        menu.addItem(.separator());add("退出 Instinct",#selector(quit))
        tray.menu=menu
    }
    @objc func reveal(){
        guard unlocked,ready else{return}
        send(["type":"show","clients":inventory()])
        #if INSTINCT_TEST
        panel.orderFrontRegardless()
        #else
        NSApp.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
        #endif
    }
    @objc private func toggle(){pause(!resident.manual)}
    @objc private func resetFromMenu(){reset()}
    @objc private func quit(){NSApp.terminate(nil)}
    private func buildPanel(){
        let area=NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1000,height:740)
        panel=Bubble(contentRect:NSRect(x:area.maxX-454,y:area.minY+20,width:434,height:560),styleMask:[.borderless],backing:.buffered,defer:false)
        panel.title="Instinct";panel.delegate=self
        panel.isFloatingPanel=true;panel.level = .floating;panel.isReleasedWhenClosed=false
        panel.hidesOnDeactivate=false;panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=true
        #if INSTINCT_TEST
        // Never accept a desktop click on the synthetic fixture, even during a long
        // expiry test. Harness clicks are sent straight to the test window.
        panel.alphaValue=0;panel.ignoresMouseEvents=true
        #endif
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        let surface=NSVisualEffectView(frame:panel.contentView!.bounds)
        surface.material = .popover;surface.blendingMode = .behindWindow;surface.state = .active
        surface.wantsLayer=true;surface.layer?.cornerRadius=24;surface.layer?.masksToBounds=true
        panel.contentView=surface
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
        config.preferences.isTextInteractionEnabled=true
        if #available(macOS 14,*){config.preferences.inactiveSchedulingPolicy = .none}
        config.userContentController.add(self,name:"instinct")
        view=CardView(frame:surface.bounds,configuration:config)
        view.autoresizingMask=[.width,.height];view.navigationDelegate=self;view.underPageBackgroundColor = .clear
        view.setValue(false,forKey:"drawsBackground")
        view.allowsMagnification=false;view.allowsBackForwardNavigationGestures=false
        surface.addSubview(view)
    }
    func windowShouldClose(_ sender:NSWindow)->Bool{
        if scene=="offer"{pass()}else if resident.enabled{panel.orderOut(nil)}else{reset()}
        return false
    }
    func webView(_ webView:WKWebView,decidePolicyFor navigationAction:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void){
        if firstLoad && navigationAction.targetFrame?.isMainFrame==true && navigationAction.request.url?.absoluteString=="about:blank" {
            firstLoad=false;decisionHandler(.allow)
        }else{decisionHandler(.cancel)}
    }
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView){
        reset(notify:false);NSApp.terminate(nil)
    }
    private func resize(_ height:Int) {
        guard (155...700).contains(height),height != lastSize else{return};lastSize=height
        let screen=panel.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
        var rect=panel.frame;rect.size.height=min(CGFloat(height),screen.height-22)
        rect.origin.y=max(screen.minY+10,min(rect.origin.y,screen.maxY-rect.height-10))
        rect.origin.x=max(screen.minX+10,min(rect.origin.x,screen.maxX-rect.width-10))
        panel.setFrame(rect,display:true);panel.invalidateShadow()
    }
    func send(_ message:Map) {
        guard view != nil,JSONSerialization.isValidJSONObject(message) else{return}
        let lease=resident.lease
        view.callAsyncJavaScript("window.instinctReceive(packet)",arguments:["packet":message],in:nil,in:.page){[weak self] result in
            if case .failure = result,self?.resident.lease==lease,self?.resident.enabled==true{
                #if INSTINCT_TEST
                print("WebView Error",result)
                #endif
                self?.reset(notify:false);NSApp.terminate(nil)
            }
        }
    }
    private func clearWork(){
        let call=waiting;waiting=nil;call?.cancel()
        let old=probing;probing=nil;old?.cancel()
        observation?.finish();observation=nil;grant=nil;pair=nil
        resident.invalidateCheck()
    }
    func reset(notify:Bool=true){
        clearWork();resident.end();notice="";receipt=nil;undoPair=nil;scene="choose";refresh()
        panel?.orderOut(nil)
        if ready && notify{send(["type":"reset","lease":resident.lease])}
    }
    private func saveChoice(_ id:String){
        selected=id
        #if !INSTINCT_TEST
        if !previousRunning{UserDefaults.standard.set(id,forKey:"client")}
        #endif
    }
    private func extras(){
        refresh()
        send(["type":"extras","lease":resident.lease,"hasFile":receipt != nil,"canUndo":undoPair != nil,"note":notice])
    }
    private func cycle(_ reason:String?=nil,inventory:Bool=false){
        guard resident.enabled else{return}
        clearWork()
        if let reason=reason{notice=reason}
        let config=resident.rotate(selected)
        let epoch=resident.lease
        scene=resident.state
        var m:Map=["type":"cycle","lease":epoch,"state":scene,"client":selected,"note":notice,"hasFile":receipt != nil,"canUndo":undoPair != nil]
        if inventory{m["clients"]=self.inventory()}
        refresh();send(m)
        guard scene=="watch" else{return}
        guard let item=Observation(config:config,registry:[],emit:{[weak self] payload in
            guard let s=self,s.resident.accepts(epoch),s.scene=="watch",s.unlocked else{return}
            var event=payload
            if event["type"] as? String=="tick"{
                event["visible"]=s.panel.isVisible
                event["eligible"]=s.resident.eligible(s.now) && s.waiting==nil && s.grant==nil &&
                    (s.observation?.until ?? 0)-s.now>85
            }
            s.send(event)
        },expire:{[weak self] reason in
            guard let s=self,s.resident.accepts(epoch) else{return}
            switch reason{
            case "idle":s.resident.away(true);s.cycle()
            case "renew":s.cycle("")
            default:s.fail("刚才没有连上，请点「继续」再试。")
            }
        }) else{return reset()}
        observation=item;item.start()
    }
    private func tick(){
        if previousRunning && ready{
            priorInstances.removeAll{$0.isTerminated}
            if !previousRunning{refresh();send(["type":"available"])}
        }
        guard resident.enabled,unlocked else{return}
        if undoPair != nil && now>=undoUntil{undoPair=nil;extras()}
        if scene=="offer",let g=grant,now>=g.ttl{pass();return}
        if scene=="busy" && now-busySince>130{fail("这次没有完成，请点「继续」再试。");return}
        if scene=="switching" || resident.manual{return}
        if resident.away(away){
            panel.orderOut(nil);cycle()
        }
    }
    private func fail(_ text:String){
        guard resident.enabled else{return}
        resident.pause(true);cycle(text)
        if unlocked{panel.orderFrontRegardless()}
    }
    private func pause(_ flag:Bool){
        guard resident.enabled,unlocked,scene != "switching",flag != resident.manual else{return}
        let hide=scene=="offer" || scene=="busy"
        if hide{panel.orderOut(nil)}
        resident.pause(flag);resident.away(away)
        cycle("")
    }
    @objc private func cancelOnce(){
        guard scene=="busy" else{return}
        panel.orderOut(nil);cycle("已停止这次处理。")
    }
    @objc private func pass(){
        guard scene=="offer" else{return}
        panel.orderOut(nil);cycle("")
    }
    @objc private func undo(){
        guard unlocked,let last=undoPair else{return}
        undoPair=nil
        let restored=now<undoUntil && last.restore()
        notice=restored ? "已恢复窗口原位。":"窗口有变化或已过 5 分钟，保留现在的位置。"
        extras()
        if !restored{reveal()}
    }
    @objc private func findFile(){
        guard unlocked,let value=receipt else{return}
        if !Handoff.locate(value){receipt=nil;notice="上次的文件已移动或更改。";extras();reveal()}
        else{panel.orderOut(nil)}
    }
    private func check(_ name:String,_ key:Int,change:Bool,activate:Bool){
        guard !previousRunning,panel.isVisible,key>0,Clients.ids.contains(name) else{return}
        if change{
            guard name != selected,scene=="paused" || scene=="watch" else{return}
            clearWork();scene="switching";refresh()
        }else{
            guard scene=="choose",selected==name else{return}
            probing?.cancel();resident.invalidateCheck()
        }
        let epoch=resident.lease
        let call=ClientCall(clients,key:key)
        probing=call
        DispatchQueue.global(qos:.utility).async{[weak self] in
            #if INSTINCT_TEST
            let status=testStatus(call,name)
            #else
            let status=call.status(name)
            #endif
            DispatchQueue.main.async{[weak self] in
                guard let s=self,s.unlocked,s.probing===call,s.resident.lease==epoch else{return}
                s.probing=nil
                if change{
                    guard s.scene=="switching" else{return}
                    if status=="ready"{
                        s.saveChoice(name);s.resident.away(s.away);s.cycle("",inventory:true)
                    }else{
                        s.resident.pause(true);s.cycle("没连上新的 AI。点「继续」仍用之前的 AI。",inventory:true)
                    }
                }else if s.scene=="choose" && s.selected==name{
                    if activate && status=="ready"{s.resident.checkedClient(name,key,s.now)}
                    s.send(["type":"checked","client":name,"key":key,"status":status,"clients":s.inventory()])
                }
            }
        }
    }
    private func start(_ msg:Map){
        guard !previousRunning,scene=="choose",panel.isVisible,panel.attachedSheet==nil,
              resident.begin(msg,selected,now) else{return reset()}
        saveChoice(selected);panel.orderOut(nil);resident.away(away);cycle("")
    }
    private func deliver(_ last:Receipt,_ call:ClientCall){
        receipt=last
        let id=selected,epoch=resident.lease
        let finish:(Bool)->Void = {[weak self] opened in
            guard let s=self,s.unlocked,s.resident.accepts(epoch),s.scene=="busy" else{return}
            let located=opened || Handoff.locate(last)
            s.panel.orderOut(nil)
            s.cycle(opened ? "已交给所选 AI。文件也已保存在电脑上。":located ? "已保存文件，没能打开 AI，已为你定位文件。":"文件已移动或修改。")
        }
        guard last.isCurrent() else{finish(false);return}
        #if INSTINCT_TEST
        if id=="claude"{testHandoff("claude",last.url);finish(true);return}
        #else
        if id=="claude"{
            guard clients.app(id) != nil else{finish(false);return}
            waiting=call
            DispatchQueue.global(qos:.utility).async {
                let ok:Bool
                do{try call.resumeClaude();ok=true}catch{ok=false}
                DispatchQueue.main.async{finish(ok)}
            }
            return
        }
        #endif
        let destination=id=="codex" ? Handoff.thread(call.thread):last.url
        guard let url=destination else{finish(false);return}
        Handoff.route(url,id,clients.app(id),completion:finish)
    }
    private func submit(_ key:Int,_ kind:String,_ body:String,job:Job?=nil){
        let cli=selected,epoch=resident.lease
        let call=ClientCall(clients,key:key)
        waiting=call
        DispatchQueue.global(qos:.utility).async{[weak self] in
            #if INSTINCT_TEST
            let result=try? testInvoke(call,cli,kind,body)
            #else
            let result=try? call.run(cli,kind:kind,text:body)
            #endif
            DispatchQueue.main.async{[weak self] in
                guard let s=self,s.unlocked,s.waiting===call,s.resident.accepts(epoch),s.selected==cli else{return}
                s.waiting=nil
                if s.away{s.resident.away(true);s.panel.orderOut(nil);s.cycle();return}
                do{
                    guard let text=result else{throw BridgeError.unavailable}
                    if let job=job{
                        guard s.scene=="busy" else{return}
                        s.deliver(try job.finish(text,home:s.outputHome),call);return
                    }
                    guard s.scene=="watch",let session=s.observation,!session.closed,!session.paused,session.clock<session.until else{return}
                    var reply:Map=["type":"reply","key":key,"lease":epoch,"text":text]
                    let value=try object(Data(text.utf8))
                    if value["decision"] as? String=="suggest"{
                        let layout=value["action"] as? String=="arrange"
                        if layout && (s.pair?.ready != true || s.undoPair != nil){
                            s.pair=nil;reply["text"]="{\"decision\":\"wait\"}";s.send(reply);return
                        }
                        if !layout{s.pair=nil}
                        let offer=try Grant(text,key:key,client:cli,files:[],delivery:.save,pair:s.pair?.labels ?? [])
                        s.grant=offer;reply["scope"]=offer.publicView
                    }else{s.pair=nil}
                    s.send(reply)
                }catch{
                    s.fail(job==nil ? "AI 刚才没能判断。请确认已登录，再点「继续」。":"这次没能完成。请确认已登录，再点「继续」。")
                }
            }
        }
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage){
        guard message.webView===view,message.frameInfo.isMainFrame,let data=message.body as? String,
              data.utf8.count<30000,let m=try? object(Data(data.utf8)),let cmd=m["cmd"] as? String else{return}
        if cmd=="ready" && !ready {
            ready=true
            #if INSTINCT_TEST
            let inventory=Clients.ids.reduce(into:Map()){$0[$1]=["cli":true,"open":true]}
            let signals=true
            #else
            let inventory=self.inventory()
            let signals=AXIsProcessTrusted()
            #endif
            send(["type":"init","selected":selected,"clients":inventory,"windowSignals":signals,"previous":previousRunning]);return
        }
        guard ready,unlocked else{return}
        let id=m["client"] as? String ?? "",key=m["key"] as? Int ?? 0
        let valid=resident.accepts(m["lease"] as? Int)
        switch cmd{
        case "loaded":
            guard !loaded else{return}
            loaded=true;reveal()
        case "size":if let h=m["height"] as? Int{resize(h)}
        case "check":check(id,key,change:false,activate:m["activate"] as? Bool==true)
        case "select":
            guard scene=="choose",panel.isVisible,Clients.ids.contains(id) else{return}
            clearWork();if m["auto"] as? Bool==true{selected=id}else{saveChoice(id)}
        case "change":
            if valid{check(id,key,change:true,activate:false)}
        case "open":
            if panel.isVisible,scene=="choose",id==selected{Handoff.front(clients.app(id))}
        case "example":
            guard panel.isVisible,scene=="choose",id==selected,m.count==2,let url=Handoff.example(id) else{return}
            let epoch=resident.lease
            Handoff.route(url,id,clients.app(id)){[weak self] ok in
                guard let s=self,s.resident.lease==epoch,s.scene=="choose",s.selected==id else{return}
                if ok{s.panel.orderOut(nil)}
                else{s.send(["type":"message","text":"没能打开，请检查这个 AI 是否已安装。"])}
            }
        case "drag":
            #if !INSTINCT_TEST
            if let e=NSApp.currentEvent,e.type == .leftMouseDown || e.type == .leftMouseDragged {panel.performDrag(with:e)}
            #endif
        case "reveal":if valid,panel.isVisible,["paused","away","watch"].contains(scene){findFile()}
        case "undo":if valid,panel.isVisible,["paused","away","watch"].contains(scene){undo()}
        case "start":if !resident.enabled{start(m)}
        case "beat":if valid,let item=observation{item.beat=item.clock}
        case "pause":
            if valid,let flag=m["paused"] as? Bool{pause(flag)}
        case "quiet":if valid{panel.orderOut(nil)}
        case "cancel":if valid{cancelOnce()}
        case "dismiss":if valid,(m["proposal"] as? Int)==grant?.key{pass()}
        case "end":if valid || scene=="choose"{reset()}
        case "invalid":if valid,scene=="watch"{fail("AI 的回复不清楚，请点「继续」再试。")}
        case "request":
            guard valid,scene=="watch" else{return}
            guard id==selected,waiting==nil,grant==nil,key>0,m["kind"] as? String=="decision",
                  let text=m["text"] as? String,var summary=try? object(Data(text.utf8)),
                  observation?.approve(summary,id)==true,resident.reserve(now) else{return fail("刚才没有连上，请点「继续」再试。")}
            #if INSTINCT_TEST
            pair=observation?.windows==true ? testPair():nil
            #else
            pair=undoPair==nil ? WindowPair.prepare(observation?.pairCandidates ?? []):nil
            #endif
            if let candidate=pair,!candidate.labels.allSatisfy((summary["foreground"] as? [String] ?? []).contains){pair=nil}
            if let candidate=pair{summary["pair"]=candidate.labels}
            guard let encoded=try? JSONSerialization.data(withJSONObject:summary,options:[.sortedKeys,.withoutEscapingSlashes]),
                let input=String(data:encoded,encoding:.utf8) else{return reset()}
            submit(key,"decision",input)
        case "offer":
            guard valid,key>0,key==grant?.key,scene=="watch",waiting==nil,grant?.client==selected,
                 let s=observation,!s.closed,!s.paused,s.clock<s.until else{return}
            observation?.finish();observation=nil;scene="offer";resident.quiet(now);refresh()
            panel.orderFrontRegardless()
        case "take":
            guard scene=="offer",let offer=grant,waiting==nil,panel.isVisible,panel.attachedSheet==nil else{return}
            panel.orderOut(nil);scene="busy";busySince=now;grant=nil;refresh()
            do{
                if offer.action=="arrange"{
                    guard let chosen=pair else{throw TakeError.changed}
                    try offer.acceptLayout(m,active:selected,pair:chosen.labels)
                    guard chosen.arrange() else{throw TakeError.changed}
                    undoPair=chosen;undoUntil=now+300
                    cycle("已并排放好。5 分钟内可以恢复原位。");return
                }
                let job=try offer.accept(m,active:selected)
                Handoff.front(clients.app(selected))
                submit(key,job.kind,job.input,job:job)
            }catch{cycle("这条建议已失效，没有继续操作。")}
        default:break
        }
    }
}
