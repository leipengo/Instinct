using System;
using System.Linq;
using System.Collections.Generic;
using Map=System.Collections.Generic.Dictionary<string,object>;
namespace Instinct {
// No stored permission or activity history. Renewing a 15-minute buffer does
// not reset the model budget or override a pause requested by the user.
internal sealed class Resident {
    readonly HashSet<string> blocks=new HashSet<string>();
    Map settings;
    string checkedId;
    int checkedKey;
    double deadline,next;
    internal int Lease{get;private set;}
    internal bool Enabled{get;private set;}
    internal bool Manual{get;private set;}
    internal bool Idle{get;private set;}
    internal bool Unlocked{get{return blocks.Count==0;}}
    internal string State{get{return !Enabled?"choose":Manual?"paused":Unlocked&&!Idle?"watch":"away";}}
    internal void Check(string id,int key,double now){
        checkedId=!Enabled&&Unlocked&&key>0&&Client.Ids.Contains(id)?id:null;
        checkedKey=key;deadline=now+15;
    }
    internal void Invalidate(){checkedId=null;}
    internal bool Begin(Map m,string selected,double now){
        string expected=checkedId;Invalidate();
        if(Enabled||!Unlocked||expected==null||expected!=selected||m.S("client")!=expected||now>=deadline||
           m.I("key")!=checkedKey||m.I("minutes")!=0||!m.B("all")||m.S("route")!="save"||m.B("folder")||
           !m.ContainsKey("ids")||!(m["ids"] is object[])||m.Strings("ids").Length!=0||
           !new[]{"input","windows","keyboard","changes","folder"}.All(k=>m.ContainsKey(k)&&m[k] is bool)||m.B("keyboard"))return false;
        settings=new Map{{"ids",new string[0]},{"all",true},{"folder",false},{"minutes",15},
             {"keyboard",false},{"input",m.B("input")},{"changes",m.B("changes")},{"windows",m.B("windows")}};
        Enabled=true;Manual=false;Idle=false;return true;
    }
    internal Map Rotate(string selected){
        ++Lease;
        if(State!="watch")return null;
        return new Map(settings){{"lease",Lease},{"client",selected}};
    }
    internal void End(){Enabled=false;Idle=false;Manual=false;settings=null;Invalidate();++Lease;}
    internal bool Accepts(int n){return Enabled&&Lease>0&&Lease==n;}
    internal void Pause(bool value){if(Enabled)Manual=value;}
    internal bool Away(bool value){string old=State;if(Enabled)Idle=value;return State!=old;}
    internal bool Block(string reason,bool value){
        bool before=Unlocked;
        if(value){blocks.Add(reason);Invalidate();}else blocks.Remove(reason);
        return before!=Unlocked;
    }
    internal bool Eligible(double now){return State=="watch"&&now>=next;}
    internal bool Reserve(double now){if(!Eligible(now))return false;next=now+300;return true;}
    internal void Quiet(double now){next=Math.Max(next,now+900);}
}
}
