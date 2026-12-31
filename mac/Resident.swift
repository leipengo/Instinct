import Foundation

/// State lives only for this process. Keep the privacy window separate from the
/// user's choice to stay active. System events never grant permission.
final class Resident {
    private(set) var lease=0
    private(set) var enabled=false
    private(set) var manual=false
    private(set) var idle=false
    private var blockers=Set<String>()
    private var checked:(Int,String,Double)?
    private(set) var next=0.0
    private var config=Map()
    var unlocked:Bool{blockers.isEmpty}
    var state:String{
        if !enabled{return "choose"}
        if manual{return "paused"}
        return unlocked && !idle ? "watch":"away"
    }
    func checkedClient(_ id:String,_ key:Int,_ now:Double){
        checked = !enabled && unlocked && key>0 && Clients.ids.contains(id) ? (key,id,now+15):nil
    }
    func invalidateCheck(){checked=nil}
    func begin(_ m:Map,_ selected:String,_ now:Double)->Bool{
        defer{checked=nil}
        guard !enabled,unlocked,let (key,id,deadline)=checked,now<deadline,id==selected,
              m["client"] as? String==id,m["key"] as? Int==key,
              m["minutes"] as? Int==0,m["all"] as? Bool==true,m["route"] as? String=="save",
              m["folder"] as? Bool==false,(m["ids"] as? [String])?.isEmpty==true,
              m["input"] as? Bool==false,let keys=m["keyboard"] as? Bool,
              let changes=m["changes"] as? Bool,let windows=m["windows"] as? Bool else{return false}
        config=["ids":[String](),"all":true,"folder":false,"minutes":15,
                "keyboard":keys,"input":false,"changes":changes,"windows":windows]
        enabled=true;manual=false;idle=false
        return true
    }
    func rotate(_ selected:String)->Map {
        lease+=1
        guard state=="watch" else{return [:]}
        var m=config;m["lease"]=lease;m["client"]=selected;return m
    }
    func end(){enabled=false;manual=false;idle=false;config=[:];checked=nil;lease+=1}
    func accepts(_ value:Int?)->Bool{enabled && lease>0 && value==lease}
    func pause(_ flag:Bool){if enabled{manual=flag}}
    @discardableResult func away(_ flag:Bool)->Bool{
        let old=state
        if enabled{idle=flag}
        return old != state
    }
    @discardableResult func block(_ reason:String,_ flag:Bool)->Bool{
        let old=unlocked
        if flag{blockers.insert(reason);checked=nil}else{blockers.remove(reason)}
        return old != unlocked
    }
    func eligible(_ now:Double)->Bool{state=="watch" && now>=next}
    func reserve(_ now:Double)->Bool{
        guard eligible(now) else{return false}
        next=now+300;return true
    }
    func quiet(_ now:Double){next=max(next,now+900)}
}
