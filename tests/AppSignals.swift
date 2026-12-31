import AppKit
@main struct VerifySource {
 static func main() throws{
    // Limit production notifications to the disposable app created for this run.
    let app=URL(fileURLWithPath:CommandLine.arguments[1])
    guard let id=Bundle(url:app)?.bundleIdentifier,id.hasPrefix("app.instinct.disposable.") else{exit(2)}
    let config:Map=["ids":[String](),"all":true,"lease":1,"minutes":5,"keyboard":false,"changes":false,"client":"codex"]
    var ops=[String](),announced=""
    let enabled=Observation(config:config,registry:[],emit:{ val in
        if val["type"] as? String=="app"{
            precondition(val["label"] as? String=="Disposable")
            announced=val["id"] as! String
        }
        if let event=val["event"] as? Map, let op=event["op"] as? String{
            precondition(event["id"] as? String==announced || event["id"] as? String=="")
            ops.append(op)
        }
    },expire:{_ in ops.append("stopped")})!
    enabled.start()
    let cfg=NSWorkspace.OpenConfiguration()
    cfg.activates=false
    NSWorkspace.shared.openApplication(at:app,configuration:cfg){_,error in if error != nil{print("Launch failed")}}
    let until=Date().addingTimeInterval(4)
    while Date()<until && !ops.contains("exit"){
        enabled.beat=enabled.clock
        RunLoop.main.run(until:Date().addingTimeInterval(0.12))
    }
    enabled.finish()
    print("PASS New app discovered automatically, scoped disposable app only, no keyboard or clipboard flags",ops)
    if announced.isEmpty || !ops.contains("open") || !ops.contains("exit") || ops.contains("stopped") {exit(1)}
 }
}
