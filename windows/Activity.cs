using System;
using System.Linq;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using Map=System.Collections.Generic.Dictionary<string,object>;

namespace Instinct {
internal sealed class Pick {
    public string id,label;
    public string[] executables;
    public Pick(string key,string caption,params string[] programs){id=key;label=caption;executables=programs;}
    public static readonly Pick[] Defaults=new[]{
        new Pick("edge","Edge","msedge"),new Pick("chrome","Chrome","chrome"),new Pick("notes","记事本","notepad"),
        new Pick("codex","Codex","Codex"),new Pick("claude","Claude","Claude"),new Pick("qoder","Qoder","Qoder"),
        new Pick("workbuddy","WorkBuddy","WorkBuddy"),new Pick("notion","Notion","Notion"),new Pick("code","VS Code","Code"),new Pick("feishu","飞书","Feishu","Lark"),
        new Pick("slack","Slack","slack"),new Pick("figma","Figma","Figma"),new Pick("word","Word","WINWORD")
    };
}
internal interface IWindowSignals {
    int Foreground();
    IEnumerable<int> VisibleFor(string name);
    uint Revision();
    bool IsIdle();
    uint? LastActivity();
}
internal interface IVisibleApps {
    Dictionary<int,string> CurrentApps();
    Tuple<IntPtr,Box> ReadWindow(int pid);
}
internal sealed class WinSignals:IWindowSignals,IVisibleApps {
    delegate bool Visitor(IntPtr hwnd,IntPtr data);
    [DllImport("user32.dll")]static extern bool EnumWindows(Visitor visitor,IntPtr data);
    [DllImport("user32.dll")]static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")]static extern IntPtr GetWindow(IntPtr hwnd,uint command);
    [DllImport("dwmapi.dll")]static extern int DwmGetWindowAttribute(IntPtr hwnd,int attribute,out int value,int size);
    readonly int own=Process.GetCurrentProcess().Id;
    public Dictionary<int,string> CurrentApps(){
        var result=new Dictionary<int,string>();
        var ids=new HashSet<int>();
        bool ok=EnumWindows((hwnd,arg)=>{
            if(!IsWindowVisible(hwnd)||GetWindow(hwnd,4)!=IntPtr.Zero)return true;
            int pid,cloaked;
            GetWindowThreadProcessId(hwnd,out pid);
            if(pid<=0||pid==own||ids.Contains(pid))return true;
            if(DwmGetWindowAttribute(hwnd,14,out cloaked,4)==0&&cloaked!=0)return true;
            if(ids.Count<512)ids.Add(pid);
            return true;
        },IntPtr.Zero);
        if(!ok)throw new InvalidOperationException();
        foreach(int pid in ids){
            try{using(var proc=Process.GetProcessById(pid)){
                if(proc.SessionId!=session||proc.MainWindowHandle==IntPtr.Zero)continue;
                result.Add(pid,proc.ProcessName);
            }}catch(ArgumentException){}catch(InvalidOperationException){}catch(System.ComponentModel.Win32Exception){}
        }
        return result;
    }
    [DllImport("user32.dll")]static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr win,out int pid);
    [DllImport("user32.dll")]static extern uint GetClipboardSequenceNumber();
    [StructLayout(LayoutKind.Sequential)]struct LastInput {public uint size,at;}
    [DllImport("user32.dll")]static extern bool GetLastInputInfo(ref LastInput info);
    readonly int session=Process.GetCurrentProcess().SessionId;
    [DllImport("user32.dll")]static extern bool GetWindowRect(IntPtr win,out Box frame);
    public Tuple<IntPtr,Box> ReadWindow(int pid){
        var win=GetForegroundWindow();int id;Box frame;
        if(win==IntPtr.Zero||pid<=0||pid==own||GetWindowThreadProcessId(win,out id)==0||id!=pid||
           !IsWindowVisible(win)||GetWindow(win,4)!=IntPtr.Zero||!GetWindowRect(win,out frame)||
           frame.Width<=0||frame.Height<=0||win!=GetForegroundWindow())return null;
        return Tuple.Create(win,frame);
    }
    public int Foreground(){int pid;GetWindowThreadProcessId(GetForegroundWindow(),out pid);return pid;}
    public uint Revision(){return GetClipboardSequenceNumber();}
    public uint? LastActivity(){
        var x=new LastInput{size=(uint)Marshal.SizeOf(typeof(LastInput))};
        return GetLastInputInfo(ref x)?(uint?)x.at:null;
    }
    public bool IsIdle(){
        var x=new LastInput{size=(uint)Marshal.SizeOf(typeof(LastInput))};
        return !GetLastInputInfo(ref x)||unchecked((uint)Environment.TickCount-x.at)>=90000;
    }
    public IEnumerable<int> VisibleFor(string name){
        var result=new List<int>();
        foreach(var process in Process.GetProcessesByName(name)){
            using(process){
                try{if(process.SessionId==session&&process.MainWindowHandle!=IntPtr.Zero)result.Add(process.Id);}
                catch(InvalidOperationException){}
                catch(System.ComponentModel.Win32Exception){}
            }
        }
        return result;
    }
}
// Windows reports a single last-input timestamp for keyboard and pointing devices.
// Discard it locally after comparing the endpoints of a complete foreground window.
internal sealed class InputWindow {
    long start=-1,last=-1;uint? initial;
    internal void Reset(){start=-1;last=-1;initial=null;}
    internal bool? Sample(long now,Func<uint?> read){
        if(now<last||now-last>2500)Reset();
        last=now;
        if(start<0){start=now;initial=read();return null;}
        if(now-start<15000)return null;
        uint? current=read();
        bool? result=initial.HasValue&&current.HasValue?(bool?)(initial.Value!=current.Value):null;
        initial=current;start=now;return result;
    }
}
internal sealed class Activity {
    internal int lease{get;private set;}
    internal string client{get;private set;}
    readonly bool changes,input,folder,all,windows;
    Tuple<IntPtr,Box> lastWindow;
    long windowAt;
    void CompareWindow(string active){
        var frame=((IVisibleApps)signals).ReadWindow(pid);
        long now=timer.ElapsedMilliseconds;
        var old=lastWindow;
        lastWindow=frame;
        long gap=now-windowAt;
        windowAt=now;
        if(old==null||frame==null||gap>2500)return;
        if(frame.Item1!=old.Item1){Event("switchWindow",active);return;}
        var a=old.Item2;var b=frame.Item2;
        if(a.left!=b.left||a.top!=b.top)Event("moveWindow",active);
        if(a.Width!=b.Width||a.Height!=b.Height)Event("resizeWindow",active);
    }
    readonly Dictionary<string,Pick> discovered=new Dictionary<string,Pick>(StringComparer.OrdinalIgnoreCase);
    readonly HashSet<string> announced=new HashSet<string>();
    bool initialized;
    int counter;
    readonly List<Tuple<string,int,string>> recent=new List<Tuple<string,int,string>>();
    internal Tuple<string,int,string>[] Recent{get{return recent.ToArray();}}
    Pick Register(string proc){
        if(string.IsNullOrWhiteSpace(proc)||System.Text.RegularExpressions.Regex.IsMatch(proc,
          @"(?i)(1password|bitwarden|authenticator|credentialui|logonui|keychain|keypass|keepass|lastpass|dashlane|proton[ .-]?pass|passwords|securityagent|密码|钥匙串|身份验证|^Instinct$|^ShellExperienceHost$|^SearchHost$)"))return null;
        Pick match;
        if(discovered.TryGetValue(proc,out match))return match;
        if(discovered.Count>=512)return null;
        var known=Pick.Defaults.FirstOrDefault(x=>x.executables.Contains(proc,StringComparer.OrdinalIgnoreCase));
        string title=known?.label??proc.Trim();
        if(title.Length>40||!System.Text.RegularExpressions.Regex.IsMatch(title,@"^[\p{L}\p{N} ._()+\-]+\z")||
            System.Text.RegularExpressions.Regex.IsMatch(title,@"(?i)\d{7}|[a-zA-Z0-9_-]{25,}|https?|sudo|powershell|token|secret"))
            title="其他应用 "+(counter+1);
        var item=discovered.Values.FirstOrDefault(x=>x.label==title)??new Pick("app"+(++counter),title,proc);
        discovered.Add(proc,item);
        return item;
    }
    readonly InputWindow period=new InputWindow();
    readonly int seconds;
    readonly Pick[] picks;
    readonly IWindowSignals signals;
    readonly Action<object> emit;
    readonly Dictionary<string,bool> seen=new Dictionary<string,bool>();
    readonly Stopwatch timer=Stopwatch.StartNew();
    string last="";
    int pid;
    int calls;
    long beat;
    uint revision;
    public bool paused{get;private set;}
    public bool closed{get;private set;}
    internal Activity(Map cfg,List<Pick> registry,IWindowSignals source,Action<object> send){
        seconds=cfg.I("minutes")*60;
        lease=cfg.I("lease");client=cfg.S("client");
        folder=cfg.B("folder");input=cfg.B("input");all=cfg.B("all");windows=all&&cfg.B("windows");
        var ids=cfg.Strings("ids");picks=registry.Where(p=>ids.Contains(p.id)).ToArray();
        if(lease<=0||!new[]{300,900,1800}.Contains(seconds)||ids.Length<1&&!folder&&!all||ids.Length>6||all&&(ids.Length!=0||folder||!(source is IVisibleApps))||
           picks.Length!=ids.Length||ids.Distinct().Count()!=ids.Length||!Client.Ids.Contains(client)||
           !(cfg["keyboard"] is bool)||cfg.B("keyboard")||!(cfg["changes"] is bool))throw new InvalidDataException();
        changes=cfg.B("changes");signals=source;emit=send;
    }
    internal bool Expired(){return closed||timer.Elapsed.TotalSeconds>=seconds||timer.ElapsedMilliseconds-beat>6000;}
    internal void Beat(){beat=timer.ElapsedMilliseconds;}
    internal void Pause(bool value){paused=value;last="";pid=0;lastWindow=null;if(all&&value){discovered.Clear();announced.Clear();}revision=0;period.Reset();seen.Clear();recent.Clear();initialized=false;}
    internal bool Reassign(string next,int nextLease){
        if(Expired()||nextLease<=lease||next==client||calls>=3||!Client.Ids.Contains(next))return false;
        Pause(paused);discovered.Clear();announced.Clear();client=next;lease=nextLease;Beat();return true;
    }
    internal void Stop(){closed=true;timer.Stop();Pause(true);discovered.Clear();announced.Clear();}
    void Event(string op,string id){
        if(all&&id.Length>0&&announced.Add(id)){
            var item=discovered.Values.First(x=>x.id==id);
            emit(new{type="app",lease,id,label=item.label});
        }
        emit(new {type="activity",lease,@event=new{op,id}});
    }
    string Capture(int front){
        var now=new HashSet<string>();
        string active="";
        foreach(var item in ((IVisibleApps)signals).CurrentApps()){
            var app=Register(item.Value);
            if(app==null)continue;
            now.Add(app.id);
            if(front==item.Key){
                active=app.id;
                if(windows&&(pid!=front||last!=active)){
                    recent.RemoveAll(x=>x.Item1==app.label);
                    recent.Add(Tuple.Create(app.label,front,item.Value));
                    if(recent.Count>2)recent.RemoveAt(0);
                }
            }
        }
        if(initialized){
            foreach(var id in now)if(!seen.ContainsKey(id))Event("open",id);
            foreach(var id in seen.Keys)if(!now.Contains(id)&&announced.Contains(id))Event("exit",id);
        }
        seen.Clear();foreach(var id in now)seen.Add(id,true);initialized=true;
        return active;
    }
    internal bool TimeForDecision{get{return timer.Elapsed.TotalSeconds+85<seconds;}}
    internal bool Renewal{get{return !closed&&timer.Elapsed.TotalSeconds>=seconds&&timer.ElapsedMilliseconds-beat<=6000;}}
    internal bool Step(bool visible,bool eligible=false){
        if(Expired())return false;
        emit(new{type="tick",visible,lease,eligible});
        if(paused)return true;
        if(signals.IsIdle())return false;
        if(!all&&picks.Length==0)return true;
        int front=signals.Foreground();
        string active=all?Capture(front):"";
        foreach(var choice in picks){
            bool present=false;
            foreach(string proc in choice.executables){
                foreach(int id in signals.VisibleFor(proc)){
                    present=true;
                    if(front==id)active=choice.id;
                }
            }
            bool previous;
            if(seen.TryGetValue(choice.id,out previous)&&previous!=present)Event(present?"open":"exit",choice.id);
            seen[choice.id]=present;
        }
        if(active.Length==0){front=0;recent.Clear();}
        if(last!=active||pid!=front){
            if(last!=active)Event("focus",active);
            last=active;pid=front;lastWindow=null;revision=0;period.Reset();
        }
        if(windows&&active.Length>0)CompareWindow(active);
        if(input&&active.Length>0){
            var flag=period.Sample(timer.ElapsedMilliseconds,signals.LastActivity);
            if(flag.HasValue)emit(new {type="activity",lease,@event=new{op="period",id=active,active=flag.Value}});
        }
        if(changes&&active.Length>0){
            uint now=signals.Revision();
            if(revision>0&&now>0&&revision!=now)Event("change",active);
            revision=now;
        }
        return true;
    }
    internal bool Allow(Map data,string id){
        if(Expired()||paused||client!=id||calls>=3||data.Count!=2||!data.ContainsKey("apps")||!data.ContainsKey("foreground"))return false;
        var rows=((IEnumerable)data["apps"]).Cast<Map>().ToArray();
        if(rows.Length<1&&!folder||rows.Length>20||rows.Length>(all?announced.Count:picks.Length))return false;
        var names=new HashSet<string>();
        foreach(var row in rows){
            string label=row.S("name");
            bool hasWindow=row.ContainsKey("windowActions");
            if(hasWindow){
                var ops=row["windowActions"] as object[];
                if(!windows||ops==null||ops.Length<1||ops.Length>3||ops.Distinct().Count()!=ops.Length||
                   ops.Any(x=>!(x is string)||!new[]{"switchWindow","moveWindow","resizeWindow"}.Contains((string)x)))return false;
            }
            if(!(all?discovered.Values.Any(p=>p.label==label&&announced.Contains(p.id)):picks.Any(p=>p.label==label))||
                !names.Add(label)||row.Count!=(changes?5:4)+(input?1:0)+(all?1:0)+(hasWindow?1:0))return false;
            if(all&&(row.I("seconds")<0||row.I("seconds")>1800))return false;
            if(input&&!new[]{"active","quiet","unknown"}.Contains(row.S("input")))return false;
            if(changes&&(row.I("changes")<0||row.I("changes")>100000))return false;
            foreach(string field in new[]{"visits","opens","exits"})if(row.I(field)<0||row.I(field)>100000)return false;
        }
        var seq=data.Strings("foreground");
        if(seq.Length>12||seq.Any(v=>!names.Contains(v)))return false;
        calls++;return true;
    }
}
}
