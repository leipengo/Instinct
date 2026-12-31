import Foundation

@main struct ResidentTests {
    static func main() throws {
        let r=Resident()
        let options:Map=["client":"workbuddy","key":8,"ids":[String](),"all":true,"minutes":0,"route":"save","folder":false,"input":false,"keyboard":true,"changes":true,"windows":true]
        precondition(!r.begin(options,"workbuddy",0) && r.state=="choose")
        r.checkedClient("codex",8,0);precondition(!r.begin(options,"workbuddy",1))
        r.checkedClient("workbuddy",8,0);precondition(!r.begin(options,"workbuddy",15))
        r.checkedClient("workbuddy",8,0);precondition(r.begin(options,"workbuddy",1))
        var old=0,decisions=0
        for period in 0..<96{
            let m=r.rotate("workbuddy")
            precondition(!r.accepts(old) && r.accepts(old+1) && m["client"] as? String=="workbuddy" && m["minutes"] as? Int==15)
            old=r.lease
            for i in 0..<900{
                let now=Double(period*900+i)
                if r.reserve(now){decisions+=1;precondition(i%300==0)}
                precondition(!r.reserve(now))
            }
        }
        precondition(decisions==288 && r.state=="watch")
        r.quiet(86400);precondition(!r.reserve(87299))
        r.away(true);precondition(r.state=="away")
        r.block("screen",true);r.block("power",true);r.away(false)
        r.block("power",false);precondition(r.state=="away" && !r.reserve(88000))
        r.pause(true);r.block("screen",false);precondition(r.state=="paused" && !r.reserve(89000))
        r.pause(false);precondition(r.state=="watch" && r.reserve(89000))
        r.pause(true);r.pause(false);precondition(!r.reserve(89001))
        r.end();r.block("power",true);r.block("power",false)
        precondition(!r.accepts(old) && !r.enabled && r.state=="choose" && !r.begin(options,"workbuddy",90000))
        let ok=#"{"type":"result","subtype":"success","result":"OK","is_error":false}"#
        precondition(ClientCall.authState("workbuddy","Authentication required.")=="login")
        precondition(ClientCall.authState("workbuddy","")=="unknown")
        precondition(ClientCall.authState("workbuddy",ok)=="ready")
        precondition(ClientCall.authState("workbuddy",ok.replacingOccurrences(of:"false",with:"true"))=="unknown")
        let id="cb59bbdb-619d-4587-879e-4186b83cc653"
        let start="{\"type\":\"thread.started\",\"thread_id\":\""+id+"\"}\n"
        let text="{\"type\":\"item.completed\",\"item\":{\"type\":\"agent_message\",\"text\":\""+id+"\"}}\n{\"type\":\"turn.completed\"}"
        precondition(ClientCall.session("codex",start+text)==id)
        precondition(ClientCall.session("codex",text)==nil && ClientCall.session("codex",start+start+text)==nil)
        precondition(Handoff.thread(id)?.absoluteString=="codex://threads/"+id && Handoff.thread(id+"?text=test")==nil)
        precondition(ClientCall.session("claude",ok.dropLast()+",\"session_id\":\""+id+"\"}")==id)
        precondition(Handoff.example("unknown")==nil && Handoff.example("workbuddy")?.absoluteString=="workbuddy://home")
        let d=try object(Data(contentsOf:URL(fileURLWithPath:"tools/clients.json")))
        for client in Clients.ids{
            let args=(d[client] as! Map)["args"] as! [String]
            let flag=client=="codex" ? "--ephemeral":"--no-session-persistence"
            precondition(ClientCall.arguments(args,client,"decision").contains(flag))
            precondition(ClientCall.arguments(args,client,"write").contains(flag) == ["workbuddy","qoder"].contains(client))
        }
        print("PASS  Swift 24 h simulated, 96 clean windows, 288 maximum checks, client binding, cooldown, overlapping locks, manual pause, end, WorkBuddy login, trusted links and session privacy")
    }
}
