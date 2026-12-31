# Exercise the same sampler and adapter parsers with a synthetic window source.
# On macOS the test adapter below uses System.Text.Json in place of System.Web.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$c=[IO.File]::ReadAllText((Join-Path $root 'windows/Client.cs'))
$a=[IO.File]::ReadAllText((Join-Path $root 'windows/Activity.cs'))
$work=Join-Path ([IO.Path]::GetTempPath()) ("instinct-tests-"+[guid]::NewGuid().ToString("N")+".json")
try{
    python3 (Join-Path $root 'tools/book.py') $work
    $book=[Convert]::ToBase64String([IO.File]::ReadAllBytes($work))
}finally{if([IO.File]::Exists($work)){[IO.File]::Delete($work)}}
$data=[Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $root 'tools/clients.json')))
$shim=@'
    internal static string Resource(string name){return Encoding.UTF8.GetString(Convert.FromBase64String(name=="book.json"?"__BOOK__":"__DEFS__"));}
    internal static object ConvertValue(System.Text.Json.JsonElement v){
        switch(v.ValueKind){
        case System.Text.Json.JsonValueKind.Object:return v.EnumerateObject().ToDictionary(p=>p.Name,p=>ConvertValue(p.Value));
        case System.Text.Json.JsonValueKind.Array:return v.EnumerateArray().Select(ConvertValue).ToArray();
        case System.Text.Json.JsonValueKind.String:return v.GetString();
        case System.Text.Json.JsonValueKind.Number:return v.GetInt32();
        case System.Text.Json.JsonValueKind.True:return true;
        case System.Text.Json.JsonValueKind.False:return false;
        default:return null;
        }
    }
    internal static Map Parse(string text){using(var doc=System.Text.Json.JsonDocument.Parse(text))return (Map)ConvertValue(doc.RootElement);}
    internal static string Format(object v){return System.Text.Json.JsonSerializer.Serialize(v);}
'@
$source=('using System.Runtime.InteropServices;'+$c.Substring(0,$c.IndexOf('    internal static string Resource'))+$shim.Replace('__DEFS__',$data).Replace('__BOOK__',$book)+$c.Substring($c.IndexOf('    internal static string S('))+$a.Substring($a.IndexOf('namespace Instinct {')))
$t=[IO.File]::ReadAllText((Join-Path $root 'windows/Takeover.cs'))
$t=$t.Substring($t.IndexOf('namespace Instinct {'))
$source='using Microsoft.Win32.SafeHandles;using System.IO.Compression;using System.Globalization;'+$source
# Non-Windows runs substitute only the file-handle API. All grant, text and save logic
# stays identical. On Windows the original CreateFileW / file identity code is exercised.
if(-not $IsWindows){
    $fake=@'
internal static class NativeFiles {
    internal static void DirectoryOnly(string p){if(!Directory.Exists(p))throw new Exception();}
    internal static string FolderId(string root){DirectoryOnly(root);return root;}
    internal static string Stat(string p,out int size){
        var file=new FileInfo(p);size=checked((int)file.Length);
        return file.LastWriteTimeUtc.Ticks+"-"+file.Length;
    }
    internal static byte[] Read(string p,string s,int size){
        int n;
        if(Stat(p,out n)!=s||n!=size)throw new Exception();
        return File.ReadAllBytes(p);
    }
}
'@
    $t=$t.Substring(0,$t.IndexOf('internal static class NativeFiles'))+$fake+$t.Substring($t.IndexOf('internal sealed class SourceFile'))
}
$source+=$t
foreach($f in @('Workbook.cs','Folder.cs','Delivery.cs','Pair.cs','Resident.cs','Routing.cs')){
   $extra=[IO.File]::ReadAllText((Join-Path $root ('windows/'+$f)))
   $source+=$extra.Substring($extra.IndexOf('namespace Instinct {'))
}
$source+=@'
namespace Instinct {
public static class Check {
    class TestWindows : IWindowSignals,IVisibleApps {
        public Tuple<IntPtr,Box> ReadWindow(int pid){
            if(pid==10)throw new InvalidOperationException("sensitive application");
            return Tuple.Create(new IntPtr(tick==6?22:11),new Box(100+tick,30,300+tick,200));
        }
        public Dictionary<int,string> CurrentApps(){
            var v=new Dictionary<int,string>{{10,"1Password"}};
            if(tick>0&&tick<8)v[100]="新应用";
            if(tick>=3)v[200]="notepad";
            return v;
        }
        public int tick;
        public int reads;
        public int Foreground(){return new[]{10,100,100,200,10,100,100,200,10}[tick];}
        public IEnumerable<int> VisibleFor(string name){
            if(name=="chrome")return tick>0&&tick<8?new[]{100}:new int[0];
            if(name=="notepad")return tick>=3?new[]{200}:new int[0];
            throw new Exception("Unexpected source");
        }
        public uint? LastActivity(){return (uint?)tick;}
        public uint Revision(){reads++;return (uint)(tick+1);}
        public bool IsIdle(){return false;}
    }
    static void Require(bool value){if(!value)throw new InvalidOperationException("Check failed");}
    static void Reject(Action block){bool failed=false;try{block();}catch{failed=true;}Require(failed);}
    class WindowStub:ITarget {
        public Box Area{get{return new Box(0,0,1440,900);}}
        internal Box Frame=new Box(200,100,700,500);
        public Box? Read(){return Frame;}
        public bool Fail;
        internal Action After;
        public bool Set(Box frame,Box expected){if(Fail||!Frame.Same(expected))return false;Frame=frame;After?.Invoke();return true;}
    }
    static void ExercisePair(){
        var a=new WindowStub();var b=new WindowStub();var orig=a.Frame;
        var names=new[]{"第一份","第二份"};
        var pair=new WindowPair(names,a,b);
        var stale=new WindowPair(names,a,b);
        Require(pair.Arrange()&&!a.Frame.Intersects(b.Frame));Require(!pair.Arrange()&&!stale.Arrange());
        Require(pair.Restore()&&a.Frame.Same(orig)&&b.Frame.Same(orig)&&!pair.Restore());
        b.Fail=true;Require(!new WindowPair(names,a,b).Arrange()&&a.Frame.Same(orig));
        b.Fail=false;pair=new WindowPair(names,a,b);Require(pair.Arrange());
        a.Frame=orig;Require(!pair.Restore());
        var manual=new Box(724,8,500,380);
        a=new WindowStub();b=new WindowStub();a.After=()=>b.Frame=manual;
        Require(!new WindowPair(names,a,b).Arrange()&&a.Frame.Same(orig)&&b.Frame.Same(manual));
        a=new WindowStub();b=new WindowStub();b.After=()=>a.Frame=manual;
        Require(!new WindowPair(names,a,b).Arrange()&&a.Frame.Same(manual)&&b.Frame.Same(orig));
        var plan=Json.Format(new{decision="suggest",action="arrange",task="把两个窗口并排放好",activity="对照资料",evidence="反复切换"});
        long now=Grant.Clock;
        var grant=new Grant(plan,7,"codex",new SourceFile[0],now,"save",names);
        var input=new Map{{"cmd","take"},{"key",8},{"proposal",7},{"client","codex"},{"ticket",Json.Parse(Json.Format(grant.PublicView())).S("ticket")}};
        Reject(()=>grant.Accept(input,"codex",now+1));
        Reject(()=>grant.AcceptLayout(input,"claude",now+1,names));
        Reject(()=>grant.AcceptLayout(input,"codex",now+1,names.Reverse().ToArray()));
        Reject(()=>grant.AcceptLayout(input,"codex",now+91*Stopwatch.Frequency,names));
        grant.AcceptLayout(input,"codex",now+1,names);
        Reject(()=>grant.AcceptLayout(input,"codex",now+1,names));
    }
    static void ExerciseGrant(){
        var home=Path.Combine(Path.GetTempPath(),"InstinctCase-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(home);
        try{
            string first=Path.Combine(home,"first.txt"),second=Path.Combine(home,"other.md");
            string a="早上集合\r\n\n穿防滑鞋",b=" 早上集合 \n携带水瓶";
            File.WriteAllText(first,a);File.WriteAllText(second,b);
            var files=SourceFile.Select(new[]{first,second});
            Reject(()=>SourceFile.Select(new[]{first,first}));
            Reject(()=>SourceFile.Select(new string[0]));
            var proposal=Json.Format(new{decision="suggest",action="organize",task="合并去重并按主题整理所选文字",activity="整理笔记",evidence="反复查阅"});
            var template=Json.Format(new{decision="suggest",action="create",task="准备一份日程",activity="整理笔记",evidence="反复查阅"});
            var ok=Json.Format(new{groups=new[]{new{title="集合路线",ids=new[]{1}},new{title="随身物品",ids=new[]{3,2}}}});
            long begin=Grant.Clock;
            Func<SourceFile[],Grant> issue=items=>new Grant(items.Length==0?template:proposal,7,"codex",items,begin);
            Func<Grant,Map> press=x=>new Map{{"cmd","take"},{"key",8},{"proposal",7},{"client","codex"},{"ticket",Json.Parse(Json.Format(x.PublicView())).S("ticket")}};
            Func<SourceFile[],Job> accept=items=>{var x=issue(items);return x.Accept(press(x),"codex",begin+1);};
            var g=issue(files);
            Require(!Json.Format(g.PublicView()).Contains(home)&&!Json.Format(g.PublicView()).Contains("早上集合"));
            Reject(()=>new Grant(template,7,"codex",files,begin));
            Reject(()=>new Grant(proposal,7,"codex",new SourceFile[0],begin));
            Reject(()=>g.Accept(press(g),"qoder",begin+1));
            Reject(()=>g.Accept(press(g),"codex",begin+90*Stopwatch.Frequency));
            foreach(var wrong in new Map{{"ticket","fake"},{"key",7},{"proposal",6},{"client","claude"},{"text","wrong"},{"cmd","other"}}){
                var m=press(g);m[wrong.Key]=wrong.Value;Reject(()=>g.Accept(m,"codex",begin+1));
            }
            var job=g.Accept(press(g),"codex",begin+1);
            Reject(()=>g.Accept(press(g),"codex",begin+2));
            Require(job.Kind=="organize"&&!job.Input.Contains("first.txt")&&!job.Input.Contains(home));
            var paragraphs=(object[])Json.Parse("{\"list\":"+job.Input+"}")["list"];
            Require(paragraphs.Length==3&&((Map)paragraphs[0]).S("text")=="早上集合");
            foreach(var bad in new[]{"{}","not json",ok.Replace("[3,2]","[3]"),ok.Replace("[3,2]","[2,2]"),ok.Replace("[1]","[false]"),ok.Replace("[1]","[4]"),ok.Replace("[1]","[\"1\"]")}){
                var invalid=accept(files);
                Reject(()=>invalid.Finish(bad,home));Reject(()=>invalid.Finish(ok,home));
            }
            var f=Path.Combine(home,"mutable.txt");
            File.WriteAllText(f,"password = dummy");
            var secret=issue(SourceFile.Select(new[]{f}));
            Reject(()=>secret.Accept(press(secret),"codex",begin+2));
            File.WriteAllText(f,"first");var snapshot=SourceFile.Select(new[]{f});
            var started=accept(snapshot);
            File.WriteAllText(f,"modified");Reject(()=>accept(snapshot));Reject(()=>started.Finish(ok,home));
            File.WriteAllText(f,new string('a',12289));Reject(()=>SourceFile.Select(new[]{f}));
            File.WriteAllBytes(f,new byte[]{0xff,0x01});Reject(()=>accept(SourceFile.Select(new[]{f})));
            File.WriteAllText(f,string.Join("\n",Enumerable.Repeat("text",121)));Reject(()=>accept(SourceFile.Select(new[]{f})));
            string folder=Path.Combine(home,"Instinct");
            Require(!Directory.Exists(folder));
            var saved=job.Finish(ok,home);
            Require(saved.Current()&&File.ReadAllText(saved.Location)==saved.Text&&saved.Text.Contains("材料1·行1，材料2·行1")&&saved.Text.Contains("材料1·行3"));
            Require(saved.Summary=="保留 3 条 · 合并 1 条重复 · 2 个主题"&&Directory.GetFiles(folder).Length==1);
            Require(File.ReadAllText(first)==a&&File.ReadAllText(second)==b);
            Reject(()=>job.Finish(ok,home));Reject(()=>Receipt.Save(home,saved.Name,"new","wrong"));
            Require(saved.Current());File.WriteAllText(saved.Location,"changed");Require(!saved.Current());
            var plain=accept(new SourceFile[0]);Require(plain.Kind=="write"&&Json.Parse(plain.Input).Count==1&&Json.Parse(plain.Input).S("task")==Json.Parse(template).S("task")&&plain.Finish("已生成文字",home).Current());
        }finally{Directory.Delete(home,true);}
    }
    static void ExerciseFolder(){
        string home=Path.Combine(Path.GetTempPath(),"InstinctFolder-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(home);
        try{
            string dir=Path.Combine(home,"data");Directory.CreateDirectory(dir);
            File.WriteAllText(Path.Combine(dir,"old.txt"),"old text");
            File.WriteAllText(Path.Combine(dir,"shared.md"),"before");
            var folder=new FolderWindow(dir);folder.Begin();
            Directory.CreateDirectory(Path.Combine(dir,"sub"));
            File.WriteAllText(Path.Combine(dir,"sub","wrong.txt"),"excluded");Require(!folder.Refresh(true));
            File.WriteAllText(Path.Combine(dir,"new.txt"),"旅途说明\n=2+3\n茶水 & <点心>\n原样 _x0041_");
            File.WriteAllText(Path.Combine(dir,"shared.md"),"茶水 & <点心>\n10:30 集合");
            Require(folder.Refresh(true)&&folder.Current.Length==2);Require(!folder.Refresh(true));
            Require(folder.Activity.Count==1&&folder.Activity[0]["added"]==1&&folder.Activity[0]["updated"]==1);
            var proposal=Json.Format(new{decision="suggest",action="organize",task="合并去重并按主题整理所选文字",activity="整理笔记",evidence="反复查阅"});
            var ok=Json.Format(new{groups=new[]{new{title="出行准备",ids=new[]{1,3,5}},new{title="原样文字",ids=new[]{2,4}}}});
            var issue=new Grant(proposal,5,"codex",folder.Current,Grant.Clock,"excel");
            var display=Json.Parse(Json.Format(issue.PublicView()));
            var ticket=new Map{{"cmd","take"},{"proposal",5},{"key",6},{"client","codex"},{"ticket",display.S("ticket")}};
            Require(display.S("route")=="excel"&&display.S("file").EndsWith(".xlsx"));
            var changed=new Map(ticket);changed["route"]="other";Reject(()=>issue.Accept(changed,"codex",Grant.Clock));
            var job=issue.Accept(ticket,"codex",Grant.Clock);
            Require(!job.Input.Contains("new.txt")&&!job.Input.Contains("old text"));
            var receipt=job.Finish(ok,home);
            Require(receipt.Current()&&receipt.Name==display.S("file")&&receipt.Text.Contains("材料2·行1"));
            var output=Environment.GetEnvironmentVariable("INSTINCT_TEST_SHEET");
            if(!string.IsNullOrEmpty(output))File.Copy(receipt.Location,output,false);
            folder.Pause();Require(folder.Activity.Count==0);File.WriteAllText(Path.Combine(dir,"newer.txt"),"paused");folder.Begin();Require(!folder.Refresh(true));
            for(int i=0;i<9;i++)File.WriteAllText(Path.Combine(dir,"overflow"+i+".txt"),"text");
            Reject(()=>folder.Refresh(true));
        }finally{Directory.Delete(home,true);}
        var input=new InputWindow();uint flag=5;int reads=0;
        Func<uint?> fn=()=>{reads++;return flag;};
        for(int i=0;i<15;i++)Require(input.Sample(i*1000,fn)==null);
        Require(reads==1);flag++;Require(input.Sample(15000,fn)==true&&reads==2);
        for(int i=16;i<30;i++)Require(input.Sample(i*1000,fn)==null);
        Require(input.Sample(30000,fn)==false);
        Require(input.Sample(35000,fn)==null);input.Reset();Require(input.Sample(36000,fn)==null);
        Require(Client.AuthState("claude","{\"loggedIn\":false}")=="login");
        Require(Client.AuthState("qoder","{\"logged_in\":true}")=="ready");
        Require(Client.AuthState("codex","Logged in")=="ready");
        Require(Client.AuthState("codex","unknown")=="unknown");
    }
    static void CheckResident(){
        var r=new Resident();
        var options=new Map{{"client","workbuddy"},{"key",8},{"ids",new object[0]},{"all",true},{"minutes",0},{"route","save"},{"folder",false},{"input",true},{"keyboard",false},{"changes",true},{"windows",true}};
        Require(!r.Begin(options,"workbuddy",0)&&r.State=="choose");
        r.Check("codex",8,0);Require(!r.Begin(options,"workbuddy",1));
        r.Check("workbuddy",8,0);Require(!r.Begin(options,"workbuddy",15));
        r.Check("workbuddy",8,0);Require(r.Begin(options,"workbuddy",1));
        int old=0,decisions=0;
        for(int period=0;period<96;period++){
            var cfg=r.Rotate("workbuddy");
            Require(!r.Accepts(old)&&r.Accepts(old+1)&&cfg.S("client")=="workbuddy"&&cfg.I("minutes")==15);
            old=r.Lease;
            for(int i=0;i<900;i++){
                int now=period*900+i;
                if(r.Reserve(now)){decisions++;Require(i%300==0);}
                Require(!r.Reserve(now));
            }
        }
        Require(decisions==288&&r.State=="watch");
        r.Quiet(86400);Require(!r.Reserve(87299));
        r.Away(true);Require(r.State=="away");
        r.Block("screen",true);r.Block("power",true);r.Away(false);
        r.Block("power",false);Require(r.State=="away"&&!r.Reserve(88000));
        r.Pause(true);r.Block("screen",false);Require(r.State=="paused"&&!r.Reserve(89000));
        r.Pause(false);Require(r.State=="watch"&&r.Reserve(89000));
        r.Pause(true);r.Pause(false);Require(!r.Reserve(89001));
        r.End();r.Block("power",true);r.Block("power",false);
        Require(!r.Accepts(old)&&!r.Enabled&&r.State=="choose"&&!r.Begin(options,"workbuddy",90000));
        const string ok="{\"type\":\"result\",\"subtype\":\"success\",\"result\":\"OK\",\"is_error\":false}";
        Require(Client.AuthState("workbuddy","Authentication required.")=="login");
        Require(Client.AuthState("workbuddy","")=="unknown");
        Require(Client.AuthState("workbuddy",ok)=="ready"&&Client.AuthState("workbuddy",ok.Replace("false","true"))=="unknown");
        string id="cb59bbdb-619d-4587-879e-4186b83cc653";
        string start="{\"type\":\"thread.started\",\"thread_id\":\""+id+"\"}\n";
        string text="{\"type\":\"item.completed\",\"item\":{\"type\":\"agent_message\",\"text\":\""+id+"\"}}\n{\"type\":\"turn.completed\"}";
        Require(Client.Session("codex",start+text)==id&&Client.Session("codex",text)==null&&Client.Session("codex",start+start+text)==null);
        Require(Handoff.ThreadLink(id)=="codex://threads/"+id&&Handoff.ThreadLink(id+"?text=test")==null);
        Require(Client.Session("claude",ok.Substring(0,ok.Length-1)+",\"session_id\":\""+id+"\"}")==id);
        Require(Handoff.Example("unknown")==null&&Handoff.Example("workbuddy")=="workbuddy://home");
        const string meta="{\"name\":\"@tencent-ai/codebuddy-code\",\"bin\":{\"codebuddy\":\"./bin/codebuddy\"}}";
        Require(Client.BuddyPackage(meta)&&!Client.BuddyPackage(meta.Replace("@tencent-ai","@other"))&&!Client.BuddyPackage(meta.Replace("./bin","../tmp")));
        var config=Json.Parse(Json.Resource("clients.json"));
        foreach(var name in Client.Ids){
            var args=((Map)config[name]).Strings("args");
            string flag=name=="codex"?"--ephemeral":"--no-session-persistence";
            Require(Client.Flags(args,name,"decision").Contains(flag));
            Require(Client.Flags(args,name,"write").Contains(flag)==(name=="qoder"||name=="workbuddy"));
            Require(Client.Arguments(args).Length>0);
        }
        Console.WriteLine("PASS  C# 24 h simulated, 96 windows, 288 maximum checks, manual pause, lock, wake, expiry, rate cap, client binding, WorkBuddy authentication, CLI flags, package checks, safe launches");
    }
    public static string Run(){
        CheckResident();
        var cfg=Json.Parse("{\"ids\":[\"chrome\",\"notes\"],\"lease\":1,\"client\":\"codex\",\"minutes\":5,\"keyboard\":false,\"changes\":false}");
        var registry=Pick.Defaults.ToList();var stub=new TestWindows();var events=new List<string>();
        Action<object> sink=msg=>{var m=Json.Parse(Json.Format(msg));if(m.S("type")=="activity"){var row=(Map)m["event"];events.Add(row.S("op")+":"+row.S("id"));}};
        var state=new Activity(cfg,registry,stub,sink);
        for(int n=0;n<9;n++){stub.tick=n;state.Beat();Require(state.Step(false));}
        Require(stub.reads==0);
        string sequence=string.Join(",",events);
        Require(sequence=="open:chrome,focus:chrome,open:notes,focus:notes,focus:,focus:chrome,focus:notes,exit:chrome,focus:");
        var summary=Json.Parse("{\"apps\":[{\"name\":\"Chrome\",\"opens\":1,\"exits\":0,\"visits\":2}],\"foreground\":[\"Chrome\"]}");
        Require(!state.Allow(summary,"qoder"));
        Require(state.Allow(summary,"codex"));
        state.Pause(true);Require(!state.Allow(summary,"codex"));Require(state.Step(true));
        state.Pause(false);Require(state.Allow(summary,"codex")&&state.Allow(summary,"codex")&&!state.Allow(summary,"codex"));
        state.Stop();Require(!state.Step(false));
        cfg["keyboard"]=true;Reject(()=>new Activity(cfg,registry,stub,sink));
        cfg["keyboard"]=false;cfg["changes"]=true;
        state=new Activity(cfg,registry,stub,sink);
        Require(!state.Allow(summary,"codex"));
        events.Clear();
        for(int n=0;n<9;n++){stub.tick=n;state.Beat();Require(state.Step(false));}
        Require(stub.reads==6&&events.Count(x=>x=="change:chrome")==2&&events.Count(x=>x=="change:notes")==0);
        ((Map)((object[])summary["apps"])[0])["changes"]=2;
        Require(state.Allow(summary,"codex"));
        cfg["ids"]=new[]{"bad"};Reject(()=>new Activity(cfg,registry,stub,sink));
        Require(Client.InventoryFlags("Name  Command Args  Env  Cwd  Status Auth\nunit a - - - disabled Unknown")["unit"]==false);
        Reject(()=>Client.InventoryFlags("unknown output"));
        var text="{\"type\":\"item.completed\",\"item\":{\"type\":\"agent_message\",\"text\":\"done\"}}\n{\"type\":\"turn.completed\"}";
        Require(Client.Parse("codex",text)=="done");
        Reject(()=>Client.Parse("codex",text.Replace("agent_message","tool_call")));
        Reject(()=>Client.Parse("codex",text.Split('\n')[0]));
        Require(Client.Parse("claude","{\"type\":\"result\",\"subtype\":\"success\",\"result\":\"ok\"}")=="ok");
        Require(Client.Parse("qoder","ok")=="ok");
        var dirs=Client.NativeDirs("codex","npm").ToArray();
        Require(dirs.Length==6&&dirs[0].Contains("codex-win32-x64")&&dirs[0].Contains("x86_64-pc-windows-msvc")&&dirs[0].EndsWith("bin"));
        Require(!Client.NativeDirs("qoder","npm").Any());
        string npmMeta=Json.Format(new{name="@qoder-ai/qodercli",type="module",bin=new{qodercli="bundle/qodercli.js"}});
        Require(Client.QoderPackage(npmMeta)&&!Client.QoderPackage(npmMeta.Replace("qodercli.js","other.js")));
        Require(!Client.QoderPackage(npmMeta.Replace("@qoder-ai","@other"))&&!Client.QoderPackage("{}"));
        var empty=Json.Parse("{\"apps\":[],\"foreground\":[]}");
        var onlyFolder=Json.Parse("{\"ids\":[],\"lease\":2,\"client\":\"codex\",\"minutes\":5,\"keyboard\":false,\"changes\":false,\"folder\":true}");
        var folderSession=new Activity(onlyFolder,registry,stub,sink);
        Require(folderSession.Allow(empty,"codex"));Require(folderSession.Reassign("qoder",3));Require(!folderSession.Reassign("claude",2));
        Require(!folderSession.Allow(empty,"codex"));Require(folderSession.Allow(empty,"qoder")&&folderSession.Allow(empty,"qoder")&&!folderSession.Allow(empty,"qoder"));
        Require(!folderSession.Reassign("claude",4));folderSession.Stop();
        var live=new Map{{"ids",new string[0]},{"lease",10},{"client","codex"},{"minutes",5},{"all",true},{"windows",true},
            {"input",true},{"changes",true},{"keyboard",false}};
        var labels=new List<string>();events.Clear();
        var dynamicApps=new Activity(live,new List<Pick>(),stub,msg=>{
            var v=Json.Parse(Json.Format(msg));
            if(v.S("type")=="app")labels.Add(v.S("label"));sink(msg);
        });
        for(int n=0;n<9;n++){stub.tick=n;dynamicApps.Beat();Require(dynamicApps.Step(false));}
        Require(labels.SequenceEqual(new[]{"新应用","记事本"}));
        Require(events.Contains("open:app1")&&events.Contains("focus:app2")&&events.Contains("exit:app1"));
        Require(events.Contains("switchWindow:app1")&&events.Contains("moveWindow:app1")&&events.Contains("resizeWindow:app1"));
        var active=new Map{{"name","新应用"},{"opens",1},{"visits",2},{"exits",1},{"seconds",21},{"input","active"},{"changes",1}};
        var feed=new Map{{"apps",new[]{active}},{"foreground",new[]{"新应用"}}};
        Require(dynamicApps.Allow(feed,"codex"));active["keyCode"]=123;Require(!dynamicApps.Allow(feed,"codex"));
        active.Remove("keyCode");active["windowActions"]=new[]{"moveWindow","moveWindow"};Require(!dynamicApps.Allow(feed,"codex"));
        active["windowActions"]=new[]{"title"};Require(!dynamicApps.Allow(feed,"codex"));
        active["windowActions"]=new[]{"switchWindow","moveWindow","resizeWindow"};Require(dynamicApps.Allow(feed,"codex"));
        active.Remove("windowActions");active["seconds"]=90000;Require(!dynamicApps.Allow(feed,"codex"));
        active["seconds"]=20;dynamicApps.Pause(true);Require(!dynamicApps.Allow(feed,"codex"));
        Require(dynamicApps.Reassign("claude",11));dynamicApps.Pause(false);Require(!dynamicApps.Allow(feed,"claude"));
        dynamicApps.Stop();
        ExerciseGrant();ExerciseFolder();ExercisePair();
        return "PASS  Simulated Win32 events, broad app discovery, window activity, sensitive app filtering, dwell time, authentic scope, opt-ins, pause, cancel, payload, call limit, client parsers, native npm paths, Qoder package validation, aliases, grants, minimal payload, expiry, tampering, secrets, replay, grouping, save and no overwrite, folder delta, XLSX, activity flags and reassign, two-window action, rollback, undo and stale state rejected";
    }
}
}
'@
Add-Type -TypeDefinition $source -Language CSharp
[Instinct.Check]::Run()
