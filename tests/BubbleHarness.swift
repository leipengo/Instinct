// Runs only when explicitly compiled with INSTINCT_TEST, which has no real activity source.
import AppKit
import WebKit
struct Failure: Error{let message:String;init(_ s:String){message=s}}
// The guard suite runs offline and only in this isolated test executable.
private let counterLock=NSLock()
private var sent=0
private var launches=[String]()
func testStatus(_ call:ClientCall,_ id:String)->String{
    if id=="codex" && (CommandLine.arguments.contains("--model") || CommandLine.arguments.contains("--codex-write")){
        return call.status(id)
    }
    return "ready"
}
func testHandoff(_ client:String,_ url:URL){
    if url==Handoff.example(client){
        print("PASS example route captured for",client)
        return
    }
    if client=="codex"{
        precondition(url.scheme=="codex" && url.host=="threads" && Handoff.thread(url.lastPathComponent)==url)
        if CommandLine.arguments.contains("--verify-thread"){
            try! url.lastPathComponent.write(toFile:CommandLine.arguments[1]+"/private-thread.txt",atomically:true,encoding:.utf8)
        }
        print("PASS new CLI thread has a valid, exact Codex deep link (launch intercepted)")
    }else{
        precondition(url.isFileURL && url.pathExtension=="txt" && url.path.hasPrefix(CommandLine.arguments[1]+"/Instinct/"))
        print("PASS verified local document route captured for",client)
    }
    launches.append(client)
}
private var quiet=false
private var waits=0
private func waitCount()->Int{counterLock.lock();defer{counterLock.unlock()};return waits}
private func recordResponse(_ value:String)->String{
    if let result=try? object(Data(value.utf8)),result.count==1,result["decision"] as? String=="wait"{
        counterLock.lock();waits+=1;quiet = !CommandLine.arguments.contains("--work") || waits>=2;counterLock.unlock()
    }
    return value
}
private func shouldStayQuiet()->Bool{counterLock.lock();defer{counterLock.unlock()};return quiet}
private func calls()->Int{counterLock.lock();defer{counterLock.unlock()};return sent}
func testPair()->WindowPair?{
    guard let ix=CommandLine.arguments.firstIndex(of:"--pair"),CommandLine.arguments.count>ix+2 else{return nil}
    print("Test runner application accessibility permission:",AXIsProcessTrusted());fflush(stdout)
    let ids=CommandLine.arguments[(ix+1)...(ix+2)].compactMap{Int32($0)}
    guard ids.count==2,ids.allSatisfy({NSRunningApplication(processIdentifier:$0)?.bundleIdentifier?.hasPrefix("app.instinct.pairtest.")==true}) else{return nil}
    let pair=WindowPair.prepare([("备忘录",ids[0]),("Chrome",ids[1])])
    print("Disposable test windows available:",pair != nil);fflush(stdout)
    return pair
}
func testInvoke(_ call:ClientCall,_ client:String,_ kind:String,_ input:String)throws->String{
    guard client=="codex" || (client=="workbuddy" && CommandLine.arguments.contains("--buddy") && !CommandLine.arguments.contains("--model")) else{throw Failure("unexpected client")}
    if kind=="decision"{
        let marker=try object(Data(input.utf8))
        let allowed:Set<String>=CommandLine.arguments.contains("--pair") && marker["pair"] != nil ? ["apps","foreground","pair"]:["apps","foreground"]
        guard Set(marker.keys)==allowed && !input.contains(".txt") && !input.contains(".md") && !input.contains("http") else{
            print("FAIL submitted fields",marker.keys.sorted());fflush(stdout);throw Failure("Wrong fields")
        }
        let rows=marker["apps"] as! [Map]
        precondition(rows.count==2)
        let fields:Set<String>=["name","opens","exits","visits","seconds","keyboard","click","scroll","changes"]
        precondition(rows.allSatisfy{Set($0.keys)==fields})
        let route=marker["foreground"] as! [String]
        precondition((CommandLine.arguments.contains("--work") ? (2...12).contains(route.count):route.count==9) && Set(route)==["Chrome","备忘录"])
        print("Verified synthetic app activity only, with no titles, paths or content.")
        print(input)
    }else{
        counterLock.lock();sent+=1;counterLock.unlock()
        precondition(kind=="write")
        let record=try object(Data(input.utf8))
        precondition(Set(record.keys)==["task"])
        print("Verified execution input contains only the accepted task.")
    }
    if CommandLine.arguments.contains("--quiet") || CommandLine.arguments.contains("--rollover"){
        guard kind=="decision" else{throw Failure("unexpected execution")}
        return recordResponse(#"{"decision":"wait"}"#)
    }
    if CommandLine.arguments.contains("--pair"),!CommandLine.arguments.contains("--model"){
        guard kind=="decision" else{throw Failure("unexpected model execution")}
        return #"{"decision":"suggest","action":"arrange","activity":"来回对照网页和笔记","evidence":"两个应用反复切换","task":"把两个窗口并排放好"}"#
    }
    if CommandLine.arguments.contains("--codex-write") && kind=="write" && client=="codex"{
        return try call.run(client,kind:kind,text:input)
    }
    if !CommandLine.arguments.contains("--model"){
        if kind=="decision"{return #"{"decision":"suggest","activity":"一边看网页，一边记重点","evidence":"浏览器与备忘录交替出现","action":"create","task":"做一份网页笔记模板"}"#}
        Thread.sleep(forTimeInterval:1.4)
        return "测试用的一份记录模板"
    }
    guard CommandLine.arguments.contains("--model") else{throw Failure("No network enabled")}
    let output=try call.run(client,kind:kind,text:input)
    if kind=="decision"{print("Real model response",output);fflush(stdout);return recordResponse(output)}
    return output
}
func exercise(_ companion: Companion) {
    Task { @MainActor in
        let web=companion.view!
        guard CommandLine.arguments.count>=2 else{exit(2)}
        let dest=URL(fileURLWithPath:CommandLine.arguments[1])
        func log(_ message:String){print(message);fflush(stdout)}
        func query(_ js:String) async throws -> String {
            let v=try await web.evaluateJavaScript("String(("+js+"))")
            return v as? String ?? "?"
        }
        func waitFor(_ condition:String,timeout:Double=8) async throws{
            let start=Date()
            while Date().timeIntervalSince(start)<timeout{
                if (try? await query(condition))=="true"{return}
                try await Task.sleep(nanoseconds:150000000)
            }
            let text=try? await query("document.body.innerText.slice(0,540)")
            throw Failure("timeout "+condition+" "+(text ?? "no body"))
        }
        func click(_ selector:String)async throws{
            log("click "+selector)
            try await waitFor("document.querySelector('"+selector+"') && !document.querySelector('"+selector+"').disabled")
            _=try await query("document.querySelector('"+selector+"').click()")
            try await Task.sleep(nanoseconds:200000000)
        }
        @MainActor func press(_ button:String)async throws {
            // App-local mouse events go through WebKit, never the shared event stream.
            let rect="document.getElementById('"+button+"').getBoundingClientRect()"
            guard let x=Double(try await query(rect+".left+"+rect+".width/2")),
                  let y=Double(try await query(rect+".top+"+rect+".height/2")) else{throw Failure("No target")}
            let point=web.convert(NSPoint(x:x,y:web.isFlipped ? y:web.bounds.height-y),to:nil)
            for type:NSEvent.EventType in [.leftMouseDown,.leftMouseUp] {
                guard let e=NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                    windowNumber:companion.panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1) else{throw Failure("Event")}
                companion.panel.sendEvent(e)
                try await Task.sleep(nanoseconds:65000000)
            }
        }
        func snap(_ title:String)async throws{
            try await Task.sleep(nanoseconds:300000000)
            let facts=try await query("JSON.stringify([innerWidth,innerHeight,document.body.dataset.page,document.querySelector('#card').scrollHeight,document.querySelector('#card').scrollWidth,document.querySelectorAll('textarea,input:not([type=checkbox])').length])")
            log(title+" "+facts)
            let img=try await web.takeSnapshot(configuration:nil)
            let r=NSBitmapImageRep(data:img.tiffRepresentation!)!
            try r.representation(using:.png,properties:[:])!.write(to:dest.appendingPathComponent(title+".png"))
        }
        do{
            try await waitFor("document.querySelector('#start') && !document.querySelector('#start').disabled")
            guard companion.panel.ignoresMouseEvents && companion.panel.alphaValue==0 else{throw Failure("Test panel was not isolated")}
            log("Isolated invisible test panel. Synthetic activity only. No user input, clipboard or Finder access.")
            try await snap("mac-home")
            guard try await query("document.querySelectorAll('input:not([type=checkbox]),textarea,#materials,#folder,#apps').length")=="0" else{throw Failure("Unexpected selectors")}
            let args=CommandLine.arguments
            let buddy=args.contains("--buddy")
            let folder=dest.appendingPathComponent("Instinct",isDirectory:true)
            try await click("#adjust");try await snap("mac-adjust")
            if buddy{
                _=try await query("document.querySelector('[data-client=workbuddy]').id='wbButton'")
                try await press("wbButton");try await waitFor("!document.querySelector('#buddyHint').hidden")
                try await snap("mac-workbuddy-settings")
            }
            try await click("#adjustDone")
            try await click("#preview");try await snap("mac-preview")
            try await press("take")
            try await waitFor("document.body.dataset.page==='choose'")
            guard !companion.panel.isVisible,calls()==0 else{throw Failure("unexpected preview behavior")}
            companion.reveal()
            try await click("#start")
            guard try await query("document.body.dataset.page==='choose'")=="true",companion.panel.isVisible else{throw Failure("synthetic script started app")}
            try await press("start")
            try await waitFor("document.body.dataset.page==='stats'",timeout:32)
            guard !companion.panel.isVisible else{throw Failure("did not minimize")}
            log("PASS native one-click activation minimized the card")
            companion.reveal();try await snap("mac-resident")
            try await press("pause")
            try await waitFor("document.getElementById('state').textContent==='已暂停'")
            try await snap("mac-paused")
            if args.contains("--switch"){
                try await click("#switchButton")
                try await snap("mac-switch")
                _=try await query("document.querySelector('[data-switch=workbuddy]').id='newClient'")
                try await press("newClient")
                try await waitFor("document.getElementById('badge').textContent==='WorkBuddy' && document.getElementById('state').textContent==='已暂停'")
                log("PASS switched to WorkBuddy without silently resuming")
                try await press("end");try await waitFor("document.body.dataset.page==='choose'")
                log("PASS");NSApp.terminate(nil);return
            }
            try await press("pause")
            try await waitFor("document.getElementById('state').textContent==='已开启'")
            try await click("#fold")
            let start=Date()
            if args.contains("--rollover"){
                guard args.contains("--quiet") && !args.contains("--model") else{throw Failure("offline fixture required")}
                while Date().timeIntervalSince(start)<950{
                    if waitCount()>1{break}
                    try await Task.sleep(nanoseconds:2000000000)
                }
                let duration=Date().timeIntervalSince(start)
                guard duration>915,waitCount()==2,!companion.panel.isVisible,calls()==0,
                    try await query("document.body.dataset.page==='stats'")=="true" else{throw Failure("failed to renew automatically")}
                companion.reveal()
                try await waitFor("document.getElementById('state').textContent==='已开启'")
                try await press("end");try await waitFor("document.body.dataset.page==='choose'")
                log("PASS actual offline app remained in tray for "+String(Int(duration))+" seconds. One synthetic check in each 15-minute window, no real model or personal activity.")
                log("PASS");NSApp.terminate(nil);return
            }
            while Date().timeIntervalSince(start)<108 {
                if shouldStayQuiet(){
                    try await Task.sleep(nanoseconds:700000000)
                    guard !companion.panel.isVisible,calls()==0,!FileManager.default.fileExists(atPath:folder.path),
                          try await query("document.body.dataset.page==='stats' && !document.querySelector('#activity').textContent")=="true" else{
                        throw Failure("wait must stay silent")
                    }
                    companion.reveal()
                    try await waitFor("document.getElementById('state').textContent==='已开启'")
                    try await snap("mac-quiet");try await press("end")
                    log("PASS wait kept card hidden, no action, no file. Resident until ended.")
                    log("PASS");NSApp.terminate(nil);return
                }
                if try await query("document.body.dataset.page") != "stats"{break}
                try await Task.sleep(nanoseconds:240000000)
            }
            try await waitFor("document.body.dataset.page==='offer' && document.querySelector('#activity').textContent.startsWith('你是不是正在')")
            let client=try await query("document.querySelector('#recommend').textContent")
            guard client==(buddy ? "WorkBuddy":"Codex"),companion.panel.isVisible else{throw Failure("wrong client or offer hidden")}
            try await snap("mac-offer");try await click("#take")
            guard try await query("document.body.dataset.page==='offer'")=="true",calls()==0 else{throw Failure("script took over")}
            if args.contains("--dismiss") || args.contains("--expire"){
                if args.contains("--dismiss"){try await press("dismiss")}
                try await waitFor("document.body.dataset.page==='stats'",timeout:97)
                guard !companion.panel.isVisible,calls()==0,launches.isEmpty else{throw Failure("unused grant")}
                log("PASS no work after dismissal or expiry. Remains active in background.")
            }else{
                let layout=try await query("document.querySelector('#consent').textContent.includes('恢复')")
                try await press("take")
                if args.contains("--cancel"){
                    companion.reveal()
                    try await waitFor("document.body.dataset.page==='working'")
                    try await press("cancel")
                    try await Task.sleep(nanoseconds:2300000000)
                }
                try await waitFor("document.body.dataset.page==='stats' && document.querySelector('#state').textContent==='已开启'",timeout:106)
                guard !companion.panel.isVisible,try await query("!document.querySelector('#answer,#answerText,#done,#result,#keep')")=="true" else{throw Failure("unexpected result screen")}
                if layout=="true"{
                    guard args.contains("--pair"),calls()==0,launches.isEmpty else{throw Failure("unexpected layout")}
                    companion.reveal()
                    try await waitFor("!document.querySelector('#undo').hidden");try await snap("mac-undo");try await press("undo")
                    try await waitFor("document.querySelector('#undo').hidden && document.querySelector('#hint').textContent.includes('已恢复')")
                    log("PASS native arrangement and rollback. No writing, no separate result page.")
                }else if args.contains("--cancel"){
                    guard !FileManager.default.fileExists(atPath:folder.path),launches.isEmpty else{throw Failure("late result accepted")}
                    log("PASS cancel suppressed late reply, storage and launch.")
                }else{
                    let files=try FileManager.default.contentsOfDirectory(atPath:folder.path)
                    guard files.count==1,calls()==1,launches.count==1 else{throw Failure("not exactly once")}
                    let content=try String(contentsOf:folder.appendingPathComponent(files[0]),encoding:.utf8)
                    guard !content.isEmpty,try await query("!document.body.innerText.includes("+String(decoding:try JSONEncoder().encode(content),as:UTF8.self)+")")=="true" else{throw Failure("content returned to renderer")}
                    if buddy{guard launches==["workbuddy"] else{throw Failure("WorkBuddy route")}}
                    if args.contains("--codex-write") || args.contains("--model"){guard launches==["codex"] else{throw Failure("missing thread")}}
                    log("PASS one accepted task, one verified document, one dispatch. Card stayed hidden. No output text rendered.")
                }
            }
            companion.reveal();try await waitFor("document.getElementById('state').textContent==='已开启'")
            try await press("end");try await waitFor("document.body.dataset.page==='choose'")
            guard !companion.panel.isVisible else{throw Failure("end did not close")}
            log("PASS");NSApp.terminate(nil)
        }catch{
            log("FAIL "+String(describing:error))
            if let text=try? await query("document.body.innerText"){log(text)}
            exit(1)
        }
    }
}
