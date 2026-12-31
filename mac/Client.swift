import Foundation
import Darwin

enum BridgeError: Error { case unavailable, invalid, interrupted }
typealias Map = [String: Any]
func object(_ data: Data) throws -> Map {
    guard let value = try JSONSerialization.jsonObject(with: data) as? Map else { throw BridgeError.invalid }
    return value
}
func matches(_ text: String, _ pattern: String) -> Bool {
    text.range(of: pattern, options: .regularExpression) != nil
}

/// Only immutable launcher definitions are bundled. Input is always sent on stdin.
final class Clients {
    let definitions: Map
    static let ids = ["codex","claude","qoder","workbuddy"]
    private let system = ProcessInfo.processInfo.environment
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private let bundleDirs = [
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS",
        "/Applications/Codex.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS",
        "/Applications/Codex.app/Contents/Resources"]
    init(_ data: Data) throws { definitions=try object(data) }

    func app(_ name: String) -> URL? {
        let candidates: [String:([String],[String])] = [
            "codex":(["Codex","ChatGPT"],["com.openai.codex"]),
            "claude":(["Claude"],["com.anthropic.claudefordesktop"]),
            "qoder":(["Qoder"],["com.qoder.app"]),
            "workbuddy":(["WorkBuddy"],["com.tencent.workbuddy.mac"])]
        guard let (files,ids)=candidates[name] else { return nil }
        for dir in [URL(fileURLWithPath:"/Applications"),home.appendingPathComponent("Applications")] {
            for file in files {
                let url=dir.appendingPathComponent(file+".app")
                guard url.resolvingSymlinksInPath().path == url.path,
                      let id=Bundle(url:url)?.bundleIdentifier, ids.contains(id) else { continue }
                return url
            }
        }
        return nil
    }
    func personalClaude() -> String? {
        guard let dir=system["CLAUDE_CONFIG_DIR"],dir.hasPrefix("/") else {return nil}
        let url=URL(fileURLWithPath:dir).resolvingSymlinksInPath().standardized
        let invalid=["/",home.path]
        guard !invalid.contains(where:{$0.caseInsensitiveCompare(url.path) == .orderedSame}),
              (try? url.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true else{return nil}
        return url.path
    }
    private func trusted(_ url: URL, name: String) -> Bool {
        let fm=FileManager.default
        guard fm.isExecutableFile(atPath:url.path) else{return false}
        let real=url.resolvingSymlinksInPath()
        guard !real.path.contains("/node_modules/.bin/") else{return false}
        var foreign=false
        for path in [real,real.deletingLastPathComponent(),url.deletingLastPathComponent()] {
            guard let a=try? fm.attributesOfItem(atPath:path.path),
                  let uid=(a[.ownerAccountID] as? NSNumber)?.uint32Value,
                  let mode=(a[.posixPermissions] as? NSNumber)?.intValue,mode & 2 == 0 else{return false}
            if uid != getuid() && uid != 0 {foreign=true}
        }
        if !foreign{return true}
        guard name=="codex",url.path==real.path,bundleDirs.contains(url.deletingLastPathComponent().path) else{return false}
        let p=Process()
        p.executableURL=URL(fileURLWithPath:"/usr/bin/codesign")
        p.arguments=["--verify","--strict","-R=anchor apple generic and identifier \"codex\" and certificate leaf[subject.OU] = \"2DC432GLL2\"",real.path]
        p.environment=["PATH":"/usr/bin:/bin"];p.currentDirectoryURL=URL(fileURLWithPath:"/")
        p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
        do {try p.run();p.waitUntilExit();return p.terminationStatus==0}catch{return false}
    }
    func node() -> URL? {
        for dir in [home.path+"/.local/bin","/opt/homebrew/bin","/usr/local/bin","/usr/bin"] {
            let node=URL(fileURLWithPath:dir).appendingPathComponent("node")
            if trusted(node,name:"node"){return node}
        }
        return nil
    }
    func companionEntry()->URL? {
        guard let app=app("workbuddy"),node() != nil else{return nil}
        let script=app.appendingPathComponent("Contents/Resources/app.asar.unpacked/cli/dist/codebuddy-lite-wb.mjs")
        guard script.resolvingSymlinksInPath().path==script.path,let a=try? FileManager.default.attributesOfItem(atPath:script.path),
              a[.type] as? FileAttributeType == .typeRegular,let uid=(a[.ownerAccountID] as? NSNumber)?.uint32Value,
              uid==getuid() || uid==0,let mode=(a[.posixPermissions] as? NSNumber)?.intValue,mode & 0o022==0 else{return nil}
        return script
    }
    func exe(_ name: String) -> URL? {
        if name=="claude",system["CLAUDE_CONFIG_DIR"] != nil,personalClaude()==nil{return nil}
        guard Clients.ids.contains(name),let def=definitions[name] as? Map,let names=def["names"] as? [String] else{return nil}
        var dirs=name=="codex" ? bundleDirs : []
        dirs += [home.path+"/.local/bin",home.path+"/.npm-global/bin",home.path+"/.qoder/bin",home.path+"/.qodercli/bin",home.path+"/.codebuddy/bin","/opt/homebrew/bin","/usr/local/bin","/usr/bin"]
        dirs += (system["PATH"] ?? "").split(separator:":").map(String.init)
        var seen=Set<String>()
        for cmd in names {
            for path in dirs where path.hasPrefix("/") && !path.contains("/node_modules/.bin") && seen.insert(path+"/"+cmd).inserted {
                guard path != fmCurrent(), path != home.path else{continue}
                let candidate=URL(fileURLWithPath:path,isDirectory:true).appendingPathComponent(cmd)
                if trusted(candidate,name:name){return candidate}
            }
        }
        return name=="workbuddy" ? companionEntry():nil
    }
    private func fmCurrent() -> String { FileManager.default.currentDirectoryPath }
    func inventory() -> Map {
        var info=Map()
        for name in Clients.ids {info[name]=["open":app(name) != nil,"cli":exe(name) != nil]}
        return info
    }
    func environment(_ name: String,_ exe: URL,_ root: URL,probe: Bool) throws -> [String:String] {
        let h=probe ? root.appendingPathComponent("home").path : home.path
        let temp=root.appendingPathComponent("tmp").path
        var env=["HOME":h,"TMPDIR":temp,"TMP":temp,"TEMP":temp,"LANG":"en_US.UTF-8","CI":"1","NO_COLOR":"1",
          "GIT_CONFIG_GLOBAL":"/dev/null","GIT_CONFIG_NOSYSTEM":"1","GIT_TERMINAL_PROMPT":"0",
          "PATH":exe.deletingLastPathComponent().path+":/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin"]
        if name=="codex" {
            if probe {env["CODEX_HOME"]=h}
            else if let c=system["CODEX_HOME"]{guard c.hasPrefix("/") else{throw BridgeError.unavailable};env["CODEX_HOME"]=c}
        }
        if name=="claude" {
            if probe{env["CLAUDE_CONFIG_DIR"]=h}
            else if let path=personalClaude(){env["CLAUDE_CONFIG_DIR"]=path}
            else if system["CLAUDE_CONFIG_DIR"] != nil{throw BridgeError.unavailable}
            env["CLAUDE_CODE_SAFE_MODE"]="1"
            for key in ["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC","DISABLE_TELEMETRY","DISABLE_ERROR_REPORTING","DISABLE_AUTOUPDATER"]{env[key]="1"}
        }
        if name=="workbuddy" {
            for key in ["CODEBUDDY_DISABLE_AUTO_MEMORY","DISABLE_TELEMETRY","DISABLE_AUTOUPDATER","DISABLE_ERROR_REPORTING"]{env[key]="1"}
        }
        return env
    }
}

final class ClientCall: @unchecked Sendable {
    let clients: Clients
    let key: Int
    private(set) var thread:String?
    private(set) var supportsDesktop=false
    private let lock=NSLock()
    private var aborted=false
    private var running: Process?
    init(_ clients: Clients, key: Int){self.clients=clients;self.key=key}
    func cancel(){
        lock.lock();defer{lock.unlock()}
        aborted=true
        if let p=running,p.isRunning { kill(p.processIdentifier,SIGKILL) }
    }
    private func invoke(_ command:URL,_ args:[String],in directory:URL,env:[String:String],text:String?=nil,status:Bool=false,allowEmpty:Bool=false) throws -> String {
        let p=Process(),output=Pipe(),input=Pipe()
        if command.pathExtension=="mjs" {
            guard command==clients.companionEntry(),let node=clients.node() else{throw BridgeError.unavailable}
            p.executableURL=node;p.arguments=[command.path]+args
        }else{p.executableURL=command;p.arguments=args}
        p.environment=env;p.currentDirectoryURL=directory
        p.standardError=status ? output:FileHandle.nullDevice;p.standardOutput=output;p.standardInput=input
        lock.lock()
        if aborted {lock.unlock();throw BridgeError.interrupted}
        do{try p.run()}catch{lock.unlock();throw BridgeError.unavailable}
        running=p;lock.unlock()
        let deadline=DispatchWorkItem{[weak self,weak p] in
            guard let self=self,let p=p else{return}
            self.lock.lock();defer{self.lock.unlock()}
            if self.running===p && p.isRunning {self.aborted=true;kill(p.processIdentifier,SIGKILL)}
        }
        DispatchQueue.global().asyncAfter(deadline:.now()+(text==nil ? 8.0 : 75.0),execute:deadline)
        defer{
            deadline.cancel()
            try? input.fileHandleForWriting.close()
            try? output.fileHandleForReading.close()
            lock.lock();running=nil;lock.unlock()
            if p.isRunning{kill(p.processIdentifier,SIGKILL)}
        }
        if let text=text {
            let data=Data(text.utf8)
            guard data.count<=32768 else{throw BridgeError.invalid}
            try input.fileHandleForWriting.write(contentsOf:data)
        }
        try input.fileHandleForWriting.close()
        var bytes=Data()
        while let chunk=try output.fileHandleForReading.read(upToCount:32768),!chunk.isEmpty {
            guard bytes.count+chunk.count<=2097152 else{throw BridgeError.invalid}
            bytes.append(chunk)
        }
        p.waitUntilExit()
        lock.lock();let stopped=aborted;lock.unlock()
        guard !stopped,(p.terminationStatus==0 || (status && p.terminationStatus==1)),let result=String(data:bytes,encoding:.utf8),allowEmpty || !result.isEmpty else{throw BridgeError.invalid}
        if status && args.last=="status" && args.contains("login") && p.terminationStatus==0{return "Logged in"}
        return result
    }
    // Use only the redacted status view. Never access account files or write global overrides.
    static func aliases(_ raw:String) throws -> [String:Bool] {
        let lines=raw.components(separatedBy:.newlines).map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty}
        if lines.count==1,matches(lines[0],#"(?i)^No MCP servers (?:configured|found)\b"#){return [:]}
        var out=[String:Bool](),header=false
        let regex=try NSRegularExpression(pattern:#"(?i)^([A-Za-z0-9_-]{1,96})\s+.*\s+(enabled|disabled)\s+[^ ]+.*$"#)
        for line in lines{
            if matches(line,#"(?i)^Name\s+(?:Command|Url)\s+.*\bStatus\s+Auth$"#){header=true;continue}
            let s=line as NSString
            guard header,let result=regex.firstMatch(in:line,range:NSRange(location:0,length:s.length)) else{throw BridgeError.invalid}
            let id=s.substring(with:result.range(at:1))
            guard out[id]==nil,out.count<80 else{throw BridgeError.invalid}
            out[id]=s.substring(with:result.range(at:2)).lowercased()=="enabled"
        }
        guard !out.isEmpty else{throw BridgeError.invalid}
        return out
    }
    static func parse(_ name:String,_ wire:String) throws -> String {
        var result=""
        if name=="codex" {
            var complete=false
            for line in wire.split(whereSeparator:{$0.isNewline}) {
                let msg=try object(Data(line.utf8))
                guard !complete,let type=msg["type"] as? String else{throw BridgeError.invalid}
                switch type{
                case "thread.started","turn.started":break
                case "turn.completed":complete=true
                case "item.started","item.completed","item.updated":
                    guard let data=msg["item"] as? Map,let kind=data["type"] as? String else{throw BridgeError.invalid}
                    if kind=="reasoning"{continue}
                    guard kind=="agent_message",data["tool_calls"]==nil,data["function_call"]==nil else{throw BridgeError.invalid}
                    if type=="item.completed",(data["phase"] as? String ?? "final_answer")=="final_answer"{result=data["text"] as? String ?? ""}
                default:throw BridgeError.invalid
                }
            }
            guard complete else{throw BridgeError.invalid}
        }else if name=="claude" || name=="workbuddy" {
            let msg=try object(Data(wire.utf8))
            guard msg["type"] as? String=="result",msg["subtype"] as? String=="success",
                msg["is_error"] as? Bool != true, msg["tool_calls"]==nil,msg["stop_reason"] as? String != "tool_use",
                (msg["permission_denials"] as? [Any] ?? []).isEmpty else{throw BridgeError.invalid}
            result=msg["result"] as? String ?? ""
        }else if name=="qoder" {result=wire}
        result=result.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !result.isEmpty,result.utf16.count<=10000 else{throw BridgeError.invalid}
        return result
    }
    // Only use the provider's envelope, never a UUID, URL or command mentioned by the model.
    static func session(_ name:String,_ wire:String)->String?{
        var ids=[String]()
        if name=="codex"{
            for line in wire.split(whereSeparator:{$0.isNewline}){
                guard let m=try? object(Data(line.utf8)) else{return nil}
                if m["type"] as? String=="thread.started"{
                    guard let id=m["thread_id"] as? String else{return nil}
                    ids.append(id)
                }
            }
        }else if name=="claude",let m=try? object(Data(wire.utf8)),m["type"] as? String=="result",
            m["subtype"] as? String=="success",let id=m["session_id"] as? String{ids=[id]}
        guard ids.count==1,let uuid=UUID(uuidString:ids[0]),ids[0].lowercased()==uuid.uuidString.lowercased() else{return nil}
        return uuid.uuidString.lowercased()
    }
    static func arguments(_ args:[String],_ id:String,_ kind:String)->[String]{
        guard kind=="write" else{return args}
        return args.filter{!(id=="codex" && $0=="--ephemeral" || id=="claude" && $0=="--no-session-persistence")}
    }
    static func workspace()throws->URL{
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent("Instinct-Sessions",isDirectory:true)
        var info=stat()
        guard mkdir(dir.path,0o700)==0 || errno==EEXIST,lstat(dir.path,&info)==0,info.st_uid==getuid(),
              info.st_mode & S_IFMT == S_IFDIR,info.st_mode & 0o077==0 else{throw BridgeError.unavailable}
        return dir
    }
    func resumeClaude()throws{
        guard supportsDesktop,let id=thread,let exe=clients.exe("claude") else{throw BridgeError.unavailable}
        let dir=try Self.workspace(),fm=FileManager.default
        let tmp=fm.temporaryDirectory.appendingPathComponent("Instinct-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:tmp.appendingPathComponent("tmp"),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        defer{try? fm.removeItem(at:tmp)}
        let env=try clients.environment("claude",exe,tmp,probe:false)
        _=try invoke(exe,["--desktop","--resume",id],in:dir,env:env,allowEmpty:true)
    }
    func status(_ name:String)->String{
        guard clients.exe(name) != nil else{return "missing"}
        return (try? prepare(name,kind:nil,text:"")) ?? "incompatible"
    }
    static func authState(_ name:String,_ output:String)->String{
        if name=="workbuddy"{
            if matches(output,#"(?i)(authentication required|please (?:log|sign) in|未登录|请先登录)"#){return "login"}
            return (try? parse(name,output))=="OK" ? "ready":"unknown"
        }
        if name=="codex"{
            if matches(output,#"(?im)^Logged in\b"#){return "ready"}
            if matches(output,#"(?im)^Not logged in\b"#){return "login"}
        }else if let map=try? object(Data(output.utf8)),
            let yes=map[name=="claude" ? "loggedIn":"logged_in"] as? Bool{return yes ? "ready":"login"}
        return "unknown"
    }
    func run(_ name:String,kind:String,text:String) throws -> String {
        try prepare(name,kind:kind,text:text)
    }
    private func prepare(_ name:String,kind:String?,text:String)throws->String {
        guard let def=clients.definitions[name] as? Map,
             let exe=clients.exe(name),let args=def["args"] as? [String] else{throw BridgeError.unavailable}
        let fm=FileManager.default
        let folder=fm.temporaryDirectory.appendingPathComponent("Instinct-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer{try? fm.removeItem(at:folder)}
        for d in ["home","probe","work","tmp"]{try fm.createDirectory(at:folder.appendingPathComponent(d),withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])}
        let probe=try clients.environment(name,exe,folder,probe:true)
        for (group,call) in [("help",["--help"]),("execHelp",["exec","--help"])]{
            guard let flags=def[group] as? [String] else{continue}
            let help=try invoke(exe,call,in:folder.appendingPathComponent("probe"),env:probe)
            let tokens=Set(help.split{!$0.isLetter && !$0.isNumber && $0 != "_" && $0 != "-"}.map(String.init))
            if name=="claude"{supportsDesktop=tokens.contains("--desktop") && tokens.contains("--resume")}
            guard flags.allSatisfy({tokens.contains($0)}) else{throw BridgeError.unavailable}
        }
        let env=try clients.environment(name,exe,folder,probe:false),cwd=folder.appendingPathComponent("work")
        if kind==nil {
            if name=="workbuddy",let message=def["probe"] as? String{
                let value=try invoke(exe,args,in:cwd,env:env,text:message,status:true)
                return Self.authState(name,value)
            }
            guard let flags=def["status"] as? [String] else{throw BridgeError.unavailable}
            let value=try invoke(exe,flags,in:cwd,env:env,status:true)
            return Self.authState(name,value)
        }
        guard let kind=kind,["write","decision","organize"].contains(kind), !text.isEmpty,text.utf16.count<=(kind=="organize" ? 20000 : 6000),
              let header=clients.definitions[kind] as? String else{throw BridgeError.invalid}
        var before=def["before"] as? [String] ?? []
        if name=="codex"{
            let initial=try ClientCall.aliases(invoke(exe,before+["mcp","list"],in:cwd,env:env))
            for id in initial.keys.sorted(){before += ["-c","mcp_servers."+id+".enabled=false"]}
            let check=try ClientCall.aliases(invoke(exe,before+["mcp","list"],in:cwd,env:env))
            guard Set(check.keys)==Set(initial.keys),!check.values.contains(true) else{throw BridgeError.invalid}
        }
        let keep=kind=="write" && (name=="claude" || name=="codex")
        let work=keep ? try Self.workspace():cwd
        let wire=try invoke(exe,before+Self.arguments(args,name,kind),in:work,env:env,text:header+text)
        let value=try Self.parse(name,wire)
        if keep{thread=Self.session(name,wire)}
        return value
    }
}
