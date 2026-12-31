using System;
using System.IO;
using System.Reflection;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;
using System.Diagnostics;
using Map=System.Collections.Generic.Dictionary<string,object>;

namespace Instinct {
internal static class Json {
    internal static string Resource(string name) {
        using(var stream=typeof(Json).Assembly.GetManifestResourceStream(name))
        using(var reader=new StreamReader(stream,Encoding.UTF8))return reader.ReadToEnd();
    }
    internal static Map Parse(string str) { return new System.Web.Script.Serialization.JavaScriptSerializer{MaxJsonLength=2097152,RecursionLimit=16}.DeserializeObject(str) as Map ?? throw new InvalidDataException(); }
    internal static string Format(object v) { return new System.Web.Script.Serialization.JavaScriptSerializer().Serialize(v); }
    internal static string S(this Map m,string key) { object v; return m.TryGetValue(key,out v)?v as string ?? "":""; }
    internal static int I(this Map m,string key) { object v;return m.TryGetValue(key,out v)&&v is int?(int)v:-1; }
    internal static bool B(this Map m,string key) { object v;return m.TryGetValue(key,out v)&&v is bool && (bool)v; }
    internal static string[] Strings(this Map m,string key) { object v;if(!m.TryGetValue(key,out v))return new string[0];return ((IEnumerable)v).Cast<string>().ToArray(); }
}
internal static class Client {
    public static readonly string[] Ids={"codex","claude","qoder","workbuddy"};
    private static readonly Map Config=Json.Parse(Json.Resource("clients.json"));
    static string Env(string name){return Environment.GetEnvironmentVariable(name)??"";}
    static readonly string Home=Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    static bool Equal(string a,string b){return string.Equals(a,b,StringComparison.OrdinalIgnoreCase);}
    static bool Local(string path){return !String.IsNullOrWhiteSpace(path)&&Regex.IsMatch(path,@"^[A-Za-z]:\\")&&!path.Contains("\0");}
    static bool Regular(string p){try{return Local(p)&&File.Exists(p)&&(File.GetAttributes(p)&FileAttributes.ReparsePoint)==0;}catch{return false;}}
    static string ClaudeHome(){
        try{
            string c=Env("CLAUDE_CONFIG_DIR");
            if(!Local(c)||!Directory.Exists(c))return "";
            c=Path.GetFullPath(c).TrimEnd('\\');
            if(c.Length<4||Equal(c,Home)||(File.GetAttributes(c)&FileAttributes.ReparsePoint)!=0)return "";
            return c;
        }catch{return "";}
    }
    internal static string Desktop(string id){
        if(!Ids.Contains(id))return null;
        string[] files=id=="codex"?new[]{@"Codex\Codex.exe",@"OpenAI\Codex\Codex.exe"}:id=="claude"?new[]{@"Claude\Claude.exe",@"AnthropicClaude\Claude.exe"}:id=="workbuddy"?new[]{@"WorkBuddy\WorkBuddy.exe",@"Tencent\WorkBuddy\WorkBuddy.exe"}:new[]{@"Qoder\Qoder.exe"};
        foreach(string root in new[]{Env("ProgramFiles"),Path.Combine(Env("LOCALAPPDATA"),"Programs"),Env("LOCALAPPDATA")})
            foreach(string rel in files){string p=Path.Combine(root,rel);if(Regular(p))return p;}
        return null;
    }
    // Resolve the platform binary of the installed npm distribution directly.
    // Native packages first. Never run a shell shim or a workspace-local package.
    internal static IEnumerable<string> NativeDirs(string id,string npm){
        if(id=="codex"){
            var bases=new[]{@"@openai\codex\node_modules\@openai\codex-win32-x64",
                            @"@openai\codex-win32-x64",@"@openai\codex"};
            foreach(string pkg in bases){
                string target=Path.Combine(npm,pkg,@"vendor\x86_64-pc-windows-msvc");
                yield return Path.Combine(target,"bin");
                yield return Path.Combine(target,"codex");
            }
        }
        if(id=="claude")yield return Path.Combine(npm,@"@anthropic-ai\claude-code\bin");
    }
    internal static bool QoderPackage(string body){
        try{
            var package=Json.Parse(body);
            if(package.S("name")!="@qoder-ai/qodercli"||package.S("type")!="module")return false;
            return ((Map)package["bin"]).S("qodercli")=="bundle/qodercli.js";
        }catch{return false;}
    }
    internal static bool BuddyPackage(string body){
        try{
            var meta=Json.Parse(body);
            string entry=((Map)meta["bin"]).S("codebuddy");
            return meta.S("name")=="@tencent-ai/codebuddy-code"&&(entry=="./bin/codebuddy"||entry=="bin/codebuddy");
        }catch{return false;}
    }
    static string NodeBinary(){
        foreach(var dir in new[]{Path.Combine(Env("ProgramFiles"),"nodejs"),Path.Combine(Env("LOCALAPPDATA"),"Programs","nodejs")}){
            var candidate=Path.Combine(dir,"node.exe");
            if(Regular(candidate))return candidate;
        }
        return null;
    }
    // Use only the fixed global package entry and Node, never .cmd, .ps1, arbitrary bin values or npx.
    static string QoderEntry(){
        if(NodeBinary()==null)return null;
        foreach(string root in new[]{Path.Combine(Env("APPDATA"),"npm"),Path.Combine(Env("ProgramFiles"),"nodejs")}){
            try{
                if(!Local(root)||root.IndexOfAny(new[]{'"','\r','\n'})>=0)continue;
                var dir=Path.GetFullPath(root);
                foreach(string name in new[]{"node_modules","@qoder-ai","qodercli"}){
                    dir=Path.Combine(dir,name);
                    if((File.GetAttributes(dir)&FileAttributes.ReparsePoint)!=0)throw new InvalidDataException();
                }
                var manifest=Path.Combine(dir,"package.json");
                if(!Regular(manifest)||new FileInfo(manifest).Length>65536||!QoderPackage(File.ReadAllText(manifest)))continue;
                var bundle=Path.Combine(dir,"bundle");
                if((File.GetAttributes(bundle)&FileAttributes.ReparsePoint)!=0)continue;
                var script=Path.Combine(bundle,"qodercli.js");
                if(Regular(script))return script;
            }catch{}
        }
        return null;
    }
    static string BuddyEntry(){
        if(NodeBinary()==null)return null;
        foreach(string root in new[]{Path.Combine(Env("APPDATA"),"npm"),Path.Combine(Env("ProgramFiles"),"nodejs")}){
            try{
                if(!Local(root)||root.IndexOfAny(new[]{'"','\n','\r'})>=0)continue;
                var dir=Path.GetFullPath(root);
                foreach(string part in new[]{"node_modules","@tencent-ai","codebuddy-code","bin"}){
                    dir=Path.Combine(dir,part);
                    if((File.GetAttributes(dir)&FileAttributes.ReparsePoint)!=0)throw new InvalidDataException();
                }
                string manifest=Path.Combine(Path.GetDirectoryName(dir),"package.json"),script=Path.Combine(dir,"codebuddy");
                if(Regular(manifest)&&new FileInfo(manifest).Length<=65536&&BuddyPackage(File.ReadAllText(manifest))&&Regular(script))return script;
            }catch{}
        }
        string app=Desktop("workbuddy");
        if(app!=null){
            var dir=Path.GetDirectoryName(app);
            try{
                foreach(string part in new[]{"resources","app.asar.unpacked","cli","dist"}){
                    dir=Path.Combine(dir,part);
                    if((File.GetAttributes(dir)&FileAttributes.ReparsePoint)!=0)return null;
                }
                var entry=Path.Combine(dir,"codebuddy-lite-wb.mjs");
                if(Regular(entry))return entry;
            }catch{}
        }
        return null;
    }
    internal static string Locate(string id){
        if(!Ids.Contains(id)||(id=="claude" && Env("CLAUDE_CONFIG_DIR")!="" && ClaudeHome()==""))return null;
        var dirs=new[]{Path.Combine(Home,".local","bin"),Path.Combine(Home,".qoder","bin"),Path.Combine(Home,".qodercli","bin"),Path.Combine(Home,".codebuddy","bin"),Path.Combine(Env("ProgramFiles"),"OpenAI","Codex")}
            .Concat(NativeDirs(id,Path.Combine(Env("APPDATA"),"npm","node_modules")))
            .Concat(NativeDirs(id,Path.Combine(Env("ProgramFiles"),"nodejs","node_modules")))
            .Concat(Env("PATH").Split(';')).Distinct(StringComparer.OrdinalIgnoreCase);
        foreach(var name in ((Map)Config[id]).Strings("names"))foreach(string folder in dirs){
            try{
                if(!Local(folder)||folder.IndexOf(@"\node_modules\.bin",StringComparison.OrdinalIgnoreCase)>=0)continue;
                var root=Path.GetFullPath(folder).TrimEnd('\\');
                if(Equal(root,Environment.CurrentDirectory)||Equal(root,AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\'))||Equal(root,Home))continue;
                var exe=Path.Combine(root,name+".exe");if(Regular(exe))return exe;
            }catch{}
        }
        return id=="qoder"?QoderEntry():id=="workbuddy"?BuddyEntry():null;
    }
    internal static object Inventory(){
        return Ids.ToDictionary(k=>k,k=>new{cli=Locate(k)!=null,open=Desktop(k)!=null});
    }
    internal static Dictionary<string,bool> InventoryFlags(string text){
        var rows=text.Split(new[]{'\r','\n'},StringSplitOptions.RemoveEmptyEntries).Select(s=>s.Trim()).Where(s=>s.Length>0).ToArray();
        var result=new Dictionary<string,bool>();
        if(rows.Length==1&&Regex.IsMatch(rows[0],@"(?i)^No MCP servers (?:configured|found)\b"))return result;
        bool header=false;
        foreach(string line in rows){
            if(Regex.IsMatch(line,@"(?i)^Name\s+(?:Command|Url)\s+.*\bStatus\s+Auth$")){header=true;continue;}
            var match=Regex.Match(line,@"(?i)^([A-Za-z0-9_-]{1,96})\s+.*\s+(enabled|disabled)\s+[^ ]+.*$");
            if(!match.Success||!header||result.Count>=80)throw new InvalidDataException();
            result.Add(match.Groups[1].Value,Equal(match.Groups[2].Value,"enabled"));
        }
        if(result.Count==0)throw new InvalidDataException();
        return result;
    }
    internal static string Parse(string id,string wire){
        string answer="";
        if(id=="codex"){
            bool done=false;
            foreach(string line in wire.Split(new[]{'\r','\n'},StringSplitOptions.RemoveEmptyEntries)){
                if(done)throw new InvalidDataException();
                Map row=Json.Parse(line);
                switch(row.S("type")){
                    case "thread.started":case "turn.started":break;
                    case "turn.completed":done=true;break;
                    case "item.started":case "item.completed":case "item.updated":
                        var data=(Map)row["item"];if(data.S("type")=="reasoning")break;
                        if(data.S("type")!="agent_message"||data.ContainsKey("tool_calls")||data.ContainsKey("function_call"))throw new InvalidDataException();
                        if(row.S("type")=="item.completed"&&(data.S("phase")==""||data.S("phase")=="final_answer"))answer=data.S("text");
                        break;
                    default:throw new InvalidDataException();
                }
            }
            if(!done)throw new InvalidDataException();
        }else if(id=="claude"||id=="workbuddy"){
            var m=Json.Parse(wire);
            if(m.S("type")!="result"||m.S("subtype")!="success"||m.B("is_error")||m.ContainsKey("tool_calls")||m.S("stop_reason")=="tool_use"||
               (m.ContainsKey("permission_denials")&&((IEnumerable)m["permission_denials"]).Cast<object>().Any()))throw new InvalidDataException();
            answer=m.S("result");
        }else if(id=="qoder")answer=wire;
        if(String.IsNullOrWhiteSpace(answer)||answer.Length>10000)throw new InvalidDataException();
        return answer.Trim();
    }
    internal static string Session(string id,string wire){
        var ids=new List<string>();
        if(id=="codex"){
            foreach(string line in wire.Split(new[]{'\r','\n'},StringSplitOptions.RemoveEmptyEntries)){
                var row=Json.Parse(line);
                if(row.S("type")=="thread.started")ids.Add(row.S("thread_id"));
            }
        }else if(id=="claude"){
            var row=Json.Parse(wire);
            if(row.S("type")=="result"&&row.S("subtype")=="success")ids.Add(row.S("session_id"));
        }
        Guid key;
        return ids.Count==1&&Guid.TryParseExact(ids[0],"D",out key)&&Equal(ids[0],key.ToString("D"))?key.ToString("D"):null;
    }
    internal sealed class Result { internal string SessionId;internal bool DesktopSupported; }
    internal static IEnumerable<string> Flags(string[] args,string id,string kind){
        return args.Where(v=>!(kind=="write"&&(id=="codex"&&v=="--ephemeral"||id=="claude"&&v=="--no-session-persistence")));
    }
    static string SessionFolder(){
        string path=Path.Combine(Path.GetTempPath(),"Instinct-Sessions");
        Directory.CreateDirectory(path);
        if(!Local(path)||(File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0)throw new InvalidDataException();
        return path;
    }
    internal static string Arguments(IEnumerable<string> words) {
        return string.Join(" ",words.Select(v=>{
            if(v=="")return "\"\"";
            if(v=="{\"disableAllHooks\":true}")return "\"{\\\"disableAllHooks\\\":true}\"";
            if(!Regex.IsMatch(v,@"^[a-zA-Z0-9_=\[\]\.\-]+$"))throw new InvalidDataException();
            return v;
        }));
    }
    static async Task<string> Read(Stream input, bool keep, CancellationToken token){
        using(var memory=new MemoryStream()){
            var chunk=new byte[8192];int total=0,n;
            while((n=await input.ReadAsync(chunk,0,chunk.Length,token).ConfigureAwait(false))!=0){
                total+=n;if(total>2097152)throw new InvalidDataException();
                if(keep)memory.Write(chunk,0,n);
            }
            return keep?new UTF8Encoding(false,true).GetString(memory.ToArray()):"";
        }
    }
    static async Task<string> Invoke(string id,string exe,IEnumerable<string> args,string dir,bool probe,CancellationToken token,string prompt=null,bool status=false,bool persistent=false,bool resume=false){
        token.ThrowIfCancellationRequested();
        string sys=Env("SystemRoot"),home=probe?Path.Combine(dir,"home"):Home;
        string parameters=Arguments(args);
        if(!Equal(Path.GetExtension(exe),".exe")){
            if(!(id=="qoder"&&Equal(exe,QoderEntry())||id=="workbuddy"&&Equal(exe,BuddyEntry())))throw new InvalidDataException();
            parameters="\""+exe+"\" "+parameters;
            exe=NodeBinary()??throw new InvalidDataException();
        }
        var info=new ProcessStartInfo(exe,parameters){
            UseShellExecute=false,CreateNoWindow=true,WorkingDirectory=persistent?SessionFolder():Path.Combine(dir,probe?"probe":"work"),
            RedirectStandardInput=true,RedirectStandardOutput=true,RedirectStandardError=true
        };
        var env=info.EnvironmentVariables;env.Clear();
        env["SystemRoot"]=sys;env["WINDIR"]=sys;env["USERPROFILE"]=home;env["HOME"]=home;
        env["TMP"]=env["TEMP"]=Path.Combine(dir,"tmp");
        env["LOCALAPPDATA"]=probe?home:Env("LOCALAPPDATA");env["APPDATA"]=probe?home:Env("APPDATA");
        env["PATH"]=string.Join(";",Path.GetDirectoryName(exe),Path.Combine(sys,"System32"),sys);
        env["GIT_CONFIG_GLOBAL"]="NUL";env["GIT_CONFIG_NOSYSTEM"]="1";env["GIT_TERMINAL_PROMPT"]="0";
        env["CI"]="1";env["NO_COLOR"]="1";env["LANG"]="en_US.UTF-8";
        if(id=="codex"){
            if(probe)env["CODEX_HOME"]=home;
            else if(Env("CODEX_HOME")!=""){
                if(!Local(Env("CODEX_HOME")))throw new InvalidDataException();
                env["CODEX_HOME"]=Env("CODEX_HOME");
            }
        }else if(id=="claude"){
            if(probe)env["CLAUDE_CONFIG_DIR"]=home;
            else if(Env("CLAUDE_CONFIG_DIR")!=""){
                if(ClaudeHome()=="")throw new InvalidDataException();
                env["CLAUDE_CONFIG_DIR"]=ClaudeHome();
            }
            env["CLAUDE_CODE_SAFE_MODE"]="1";
            foreach(string flag in new[]{"CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC","DISABLE_TELEMETRY","DISABLE_ERROR_REPORTING","DISABLE_AUTOUPDATER"})env[flag]="1";
        }
        if(id=="workbuddy"){
            foreach(string flag in new[]{"CODEBUDDY_DISABLE_AUTO_MEMORY","DISABLE_TELEMETRY","DISABLE_AUTOUPDATER","DISABLE_ERROR_REPORTING"})env[flag]="1";
        }
        using(var child=new Process{StartInfo=info})
        using(var abort=CancellationTokenSource.CreateLinkedTokenSource(token)){
            abort.CancelAfter(prompt==null?8500:75000);
            if(!child.Start())throw new InvalidDataException();
            using(abort.Token.Register(()=>{try{if(!child.HasExited)child.Kill();}catch{}})){
                try{
                    var output=Read(child.StandardOutput.BaseStream,true,abort.Token);
                    var ignore=Read(child.StandardError.BaseStream,status,abort.Token);
                    if(prompt!=null){
                        var bytes=new UTF8Encoding(false).GetBytes(prompt);
                        if(bytes.Length>32768)throw new InvalidDataException();
                        await child.StandardInput.BaseStream.WriteAsync(bytes,0,bytes.Length,abort.Token).ConfigureAwait(false);
                    }
                    child.StandardInput.BaseStream.Close();
                    while(!child.WaitForExit(75)){
                        abort.Token.ThrowIfCancellationRequested();
                        if(output.IsFaulted||ignore.IsFaulted)throw new InvalidDataException();
                    }
                    var all=Task.WhenAll(output,ignore);
                    if(await Task.WhenAny(all,Task.Delay(2000,abort.Token)).ConfigureAwait(false)!=all)throw new InvalidDataException();
                    await all.ConfigureAwait(false);
                    abort.Token.ThrowIfCancellationRequested();
                    if(resume&&child.ExitCode==0)return "ok";
                    if(status&&id=="codex"&&child.ExitCode==0)return "Logged in";
                    if(status&&(child.ExitCode==0||child.ExitCode==1))return string.IsNullOrWhiteSpace(output.Result)?ignore.Result:output.Result;
                    if(child.ExitCode!=0||String.IsNullOrWhiteSpace(output.Result))throw new InvalidDataException();
                    return output.Result;
                }finally{if(!child.HasExited)try{child.Kill();}catch{}}
            }
        }
    }
    internal static string AuthState(string id,string output){
        if(id=="workbuddy"){
            if(Regex.IsMatch(output,@"(?i)(authentication required|please (?:log|sign) in|未登录|请先登录)"))return "login";
            try{return Parse(id,output)=="OK"?"ready":"unknown";}catch{return "unknown";}
        }
        if(id=="codex"){
            if(Regex.IsMatch(output,@"(?im)^Logged in\b"))return "ready";
            if(Regex.IsMatch(output,@"(?im)^Not logged in\b"))return "login";
        }else{
            try{var m=Json.Parse(output);var k=id=="claude"?"loggedIn":"logged_in";if(m.ContainsKey(k)&&m[k] is bool)return m.B(k)?"ready":"login";}catch{}
        }
        return "unknown";
    }
    internal static async Task<string> Status(string id,CancellationToken token){
        if(Locate(id)==null)return "missing";
        try{return await Prepare(id,null,"",token).ConfigureAwait(false);}catch{return "incompatible";}
    }
    internal static async Task<bool> ResumeClaude(Result result,CancellationToken token){
        Guid id;
        if(!result.DesktopSupported||!Guid.TryParseExact(result.SessionId,"D",out id)||Desktop("claude")==null)return false;
        string dir=Path.Combine(Path.GetTempPath(),"Instinct-"+Guid.NewGuid().ToString("N"));
        try{
            Directory.CreateDirectory(Path.Combine(dir,"tmp"));
            return await Invoke("claude",Locate("claude")??throw new InvalidDataException(),new[]{"--desktop","--resume",id.ToString("D")},dir,false,token,null,false,true,true).ConfigureAwait(false)=="ok";
        }catch{return false;}finally{try{Directory.Delete(dir,true);}catch{}}
    }
    internal static Task<string> Run(string id,string kind,string text,CancellationToken token,Result output=null){
        if(!Ids.Contains(id)||(kind!="decision"&&kind!="write"&&kind!="organize")||text.Length>(kind=="organize"?20000:6000)||text.Length<2)throw new InvalidDataException();
        return Prepare(id,kind,text,token,output);
    }
    static async Task<string> Prepare(string id,string kind,string text,CancellationToken token,Result output=null){
        string exe=Locate(id)??throw new InvalidOperationException();
        Map cfg=(Map)Config[id];
        string folder=Path.Combine(Path.GetTempPath(),"Instinct-"+Guid.NewGuid().ToString("N"));
        try{
            foreach(string d in new[]{"home","tmp","probe","work"})Directory.CreateDirectory(Path.Combine(folder,d));
            foreach(string key in new[]{"help","execHelp"}){
                if(!cfg.ContainsKey(key))continue;
                var help=await Invoke(id,exe,key=="help"?new[]{"--help"}:new[]{"exec","--help"},folder,true,token).ConfigureAwait(false);
                var flags=Regex.Matches(help,@"-{1,2}[a-zA-Z][\w-]*").Cast<Match>().Select(m=>m.Value).ToList();
                if(output!=null&&id=="claude")output.DesktopSupported=flags.Contains("--desktop")&&flags.Contains("--resume");
                if(!cfg.Strings(key).All(flags.Contains))throw new InvalidOperationException();
            }
            if(kind==null&&id=="workbuddy")return AuthState(id,await Invoke(id,exe,cfg.Strings("args"),folder,false,token,cfg.S("probe"),true).ConfigureAwait(false));
            if(kind==null)return AuthState(id,await Invoke(id,exe,cfg.Strings("status"),folder,false,token,null,true).ConfigureAwait(false));
            var before=cfg.Strings("before").ToList();
            if(id=="codex"){
                var list=new[]{"mcp","list"};
                var inventory=InventoryFlags(await Invoke(id,exe,before.Concat(list),folder,false,token).ConfigureAwait(false));
                foreach(string alias in inventory.Keys){before.Add("-c");before.Add("mcp_servers."+alias+".enabled=false");}
                var checkedList=InventoryFlags(await Invoke(id,exe,before.Concat(list),folder,false,token).ConfigureAwait(false));
                if(checkedList.Count!=inventory.Count||checkedList.Any(kv=>kv.Value||!inventory.ContainsKey(kv.Key)))throw new InvalidDataException();
            }
            bool keep=kind=="write"&&(id=="codex"||id=="claude");
            var reply=await Invoke(id,exe,before.Concat(Flags(cfg.Strings("args"),id,kind)),folder,false,token,Config.S(kind)+text,false,keep).ConfigureAwait(false);
            string complete=Parse(id,reply);
            if(keep&&output!=null)output.SessionId=Session(id,reply);
            return complete;
        }finally{try{Directory.Delete(folder,true);}catch{}}
    }
}
}
