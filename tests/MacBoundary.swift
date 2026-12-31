import Foundation

@main struct MacBoundary {
    static func main() throws {
        let config:Map=["ids":["chrome","notes"],"client":"codex","lease":1,"minutes":5,"keyboard":false,"changes":false]
        func make(_ options:Map)->Observation?{Observation(config:options,registry:choices,emit:{_ in},expire:{_ in})}
        let s=make(config)!
        var row:Map=["name":"Chrome","opens":1,"exits":0,"visits":1]
        func allowed(_ name:String="codex")->Bool{s.approve(["apps":[row],"foreground":["Chrome"]],name)}
        precondition(!allowed("qoder"))
        row["changes"]=4;precondition(!allowed());row["changes"]=nil
        row["keyboard"]="active";precondition(!allowed());row["keyboard"]=nil
        row["content"]="unwanted";precondition(!allowed());row["content"]=nil
        precondition(!s.approve(["apps":[row],"foreground":["Other"]],"codex"))
        precondition(!s.approve(["apps":[row],"foreground":["Chrome"],"url":"other"],"codex"))
        precondition(allowed()&&allowed()&&allowed() && !allowed())
        s.finish();precondition(!allowed())
        var invalid=config;invalid["ids"]=["chrome","chrome"];precondition(make(invalid)==nil)
        invalid["ids"]=["missing"];precondition(make(invalid)==nil)
        invalid=config;invalid["minutes"]=90;precondition(make(invalid)==nil)
        var live=config
        live["ids"]=[String]();live["all"]=true;live["windows"]=true;live["keyboard"]=true;live["changes"]=true
        let any=make(live)!
        precondition(any.register(bundle:"app.protected.passwords",label:"Passwords").isEmpty)
        precondition(any.register(bundle:"app.public.writer",label:"写作助手")=="app1")
        precondition(any.register(bundle:"app.public.writer",label:"另一个名字")=="app1")
        precondition(any.register(bundle:"app.other",label:"Unknown / private.txt")=="app2")
        precondition(any.selected.last?.label=="其他应用 2")
        var sample:Map=["name":"写作助手","opens":1,"visits":1,"exits":0,"seconds":20,"changes":0,
                        "keyboard":"active","click":"quiet","scroll":"unknown"]
        func submit()->Bool{any.approve(["apps":[sample],"foreground":["写作助手"]],"codex")}
        precondition(submit());sample["keyCode"]=42;precondition(!submit());sample["keyCode"]=nil
        sample["click"]=12;precondition(!submit());sample["click"]="quiet"
        sample["seconds"]=100000;precondition(!submit());sample["seconds"]=10
        sample["windowActions"]=["moveWindow","moveWindow"];precondition(!submit())
        sample["windowActions"]=["windowTitle"];precondition(!submit())
        sample["windowActions"]=["switchWindow","moveWindow","resizeWindow"];precondition(submit())
        any.pause(true);precondition(any.selected.isEmpty)
        any.paused=true;precondition(any.register(bundle:"app.pause",label:"暂停时").isEmpty)
        precondition(any.reassign("claude",lease:2));precondition(any.selected.isEmpty);any.finish()
        precondition(any.register(bundle:"app.ended",label:"结束时").isEmpty)
        print("PASS  Broad app discovery, sensitive app exclusion, unknown label redaction, bounded fields and reassignment cleanup")
        let noExtras=try ClientCall.aliases("No MCP servers configured.")
        precondition(noExtras.isEmpty)
        let table="Name  Command  Args  Env  Cwd  Status  Auth\nfake a - - - disabled Unsupported"
        let flags=try ClientCall.aliases(table);precondition(flags==["fake":false])
        precondition((try? ClientCall.aliases("Unknown format"))==nil)
        let wire="{\"type\":\"item.completed\",\"item\":{\"type\":\"agent_message\",\"text\":\"ok\"}}\n{\"type\":\"turn.completed\"}"
        let ok=try ClientCall.parse("codex",wire);precondition(ok=="ok")
        precondition((try? ClientCall.parse("codex",wire.replacingOccurrences(of:"agent_message",with:"tool_call")))==nil)
        precondition((try? ClientCall.parse("codex","{\"type\":\"item.started\"}"))==nil)
        print("PASS  Mac scope enforcement, cost cap, closed session, unknown clients, response parsing and tool restrictions")
    }
}
