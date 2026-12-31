import Foundation
import Darwin

@main struct TestTakeover {
    static func reject<T>(_ code:TakeError?=nil,_ f:()throws->T,file:StaticString=#fileID,line:UInt=#line){
        do{_ = try f();fatalError("Expected rejection",file:file,line:line)}
        catch{if let code=code{precondition((error as? TakeError)==code,"Unexpected \(error)",file:file,line:line)}}
    }
    static func main() throws {
        let fm=FileManager.default, home=fm.temporaryDirectory.appendingPathComponent("Takeover-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:home,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer{try? fm.removeItem(at:home)}
        let folder=home.appendingPathComponent("Instinct")
        func make(_ name:String,_ content:String)throws->URL{
            let path=home.appendingPathComponent(name)
            try Data(content.utf8).write(to:path,options:.withoutOverwriting)
            return path
        }
        let a=try make("first.txt","\u{feff}整理路线 \r\n\r\n携带雨具\r\n"),b=try make("next.md"," 整理路线\n自带水瓶\n")
        let initial=try [a,b].map{try Data(contentsOf:$0)}
        let files=try SourceFile.select([a,b])
        let organize=#"{"decision":"suggest","activity":"正在整理行程","evidence":"有重复切换","action":"organize","task":"合并去重并按主题整理所选文字"}"#
        let create=#"{"decision":"suggest","activity":"正在整理行程","evidence":"有重复切换","action":"create","task":"拟一份行程记录模板"}"#
        let ok=#"{"groups":[{"title":"行程安排","ids":[1]},{"title":"随身用品","ids":[3,2]}]}"#
        func proposal(_ inputs:[SourceFile])throws->Grant{try Grant(inputs.isEmpty ? create:organize,key:4,client:"codex",files:inputs,now:1)}
        func click(_ grant:Grant)->Map{["cmd":"take","key":5,"proposal":4,"client":"codex","ticket":grant.token]}
        func start(_ inputs:[SourceFile])throws->Job{let g=try proposal(inputs);return try g.accept(click(g),active:"codex",now:2)}
        reject(.selection){try SourceFile.select([])}
        reject(.selection){try SourceFile.select([a,a])}
        reject(.selection){try SourceFile.select([make("bad.csv","abc")])}
        reject(.selection){try SourceFile.select([make(".secret.txt","abc")])}
        reject(.selection){try SourceFile.select([make("empty.txt","")])}
        reject(.selection){try SourceFile.select([make("huge.txt",String(repeating:"s",count:12289))])}
        reject(.selection){try SourceFile.select([a,make("all.txt",String(repeating:"k",count:12288))])}
        let symlink=home.appendingPathComponent("jump.md");try fm.createSymbolicLink(at:symlink,withDestinationURL:a)
        reject(.selection){try SourceFile.select([symlink])}
        let shared=try make("shared.txt","本地样例"),hard=home.appendingPathComponent("linked.md")
        try fm.linkItem(at:shared,to:hard)
        reject(.selection){try SourceFile.select([hard])}
        let inputs=try (1...9).map{try make("input\($0).md","sample")}
        reject(.selection){try SourceFile.select(inputs)}
        let eight=try SourceFile.select(Array(inputs.prefix(8)));precondition(eight.count==8)
        reject(.invalid){try Grant(organize,key:4,client:"codex",files:[])}
        reject(.invalid){try Grant(create,key:4,client:"codex",files:files)}
        reject(.invalid){try Grant(organize,key:4,client:"other",files:files)}
        let pairRaw=#"{"decision":"suggest","activity":"对照两份资料","evidence":"多次来回切换","action":"arrange","task":"把两个窗口并排放好"}"#
        let pair=["阅读器","笔记本"]
        let pg=try Grant(pairRaw,key:4,client:"codex",files:[],pair:pair,now:1)
        reject(.invalid){try pg.accept(click(pg),active:"codex",now:45)}
        reject(.invalid){try pg.acceptLayout(click(pg),active:"claude",pair:pair,now:45)}
        reject(.invalid){try pg.acceptLayout(click(pg),active:"codex",pair:pair.reversed(),now:45)}
        reject(.invalid){try pg.acceptLayout(click(pg),active:"codex",pair:pair,now:92)}
        try pg.acceptLayout(click(pg),active:"codex",pair:pair,now:45)
        reject(.invalid){try pg.acceptLayout(click(pg),active:"codex",pair:pair,now:46)}
        print("PASS  Layout consent requires the correct target pair, client, expiration and one-use token")
        let g=try proposal(files)
        let view=try JSONSerialization.data(withJSONObject:g.publicView)
        let shown=String(data:view,encoding:.utf8)!
        precondition(!shown.contains(home.path) && !shown.contains("携带雨具"))
        let accept=click(g)
        for bad:Map in [["cmd":"run"],["key":4],["proposal":3],["client":"qoder"],["ticket":"invalid"],["text":"data"],["path":"/tmp/bad"] ] {
            reject(.invalid){try g.accept(accept.merging(bad){_,v in v},active:"codex",now:2)}
        }
        reject(.invalid){try g.accept(accept,active:"claude",now:2)}
        reject(.invalid){try g.accept(accept,active:"codex",now:91)}
        let job=try g.accept(accept,active:"codex",now:45)
        precondition(job.kind=="organize" && !job.input.contains("first.txt") && !job.input.contains(home.path))
        let body=try JSONSerialization.jsonObject(with:Data(job.input.utf8)) as! [Map]
        precondition(body.map{$0["text"] as! String}==["整理路线","携带雨具","自带水瓶"])
        reject(.invalid){try g.accept(accept,active:"codex",now:46)}
        print("PASS  metadata only, limits, links, client, ticket, unexpected fields, expiry, replay, exact deduplication, no paths in model input")
        for invalid in ["{}", "bad json", #"{"groups":[]}"#,
            ok.replacingOccurrences(of:"3,2",with:"3"),
            ok.replacingOccurrences(of:"3,2",with:"2,2"),
            ok.replacingOccurrences(of:"3,2",with:"4,2"),
            ok.replacingOccurrences(of:"[1]",with:"[true]"),
            ok.replacingOccurrences(of:"[1]",with:"[1.5]"),
            ok.replacingOccurrences(of:"[1]",with:"[\"1\"]"),
            ok.replacingOccurrences(of:"行程安排",with:"<script>"),
            ok.replacingOccurrences(of:"行程安排",with:"随身用品"),
            ok.replacingOccurrences(of:"\"ids\"",with:"\"body\":\"arbitrary\",\"ids\"")]{
            let bad=try start(files)
            reject{try bad.finish(invalid,home:home)}
            reject(.invalid){try bad.finish(ok,home:home)}
        }
        let sensitive=try SourceFile.select([make("sample.txt","password = pretend")])
        let secretGrant=try proposal(sensitive)
        reject(.sensitive){try secretGrant.accept(click(secretGrant),active:"codex",now:2)}
        reject(.invalid){try secretGrant.accept(click(secretGrant),active:"codex",now:3)}
        let junk=try make("broken.txt","abc")
        try Data([0xff,0x01,0x00]).write(to:junk)
        reject(.format){try start(SourceFile.select([junk]))}
        reject(.format){try start(SourceFile.select([make("blank.txt","  \n\n")]))}
        reject(.format){try start(SourceFile.select([make("many.txt",String(repeating:"X\n",count:121))]))}
        let mutable=try make("mutable.md","first change")
        let original=try SourceFile.select([mutable])
        let ongoing=try start(original)
        try Data("same length!".utf8).write(to:mutable,options:.atomic)
        reject(.changed){try start(original)}
        reject(.changed){try ongoing.finish(ok,home:home)}
        precondition(!fm.fileExists(atPath:folder.path))
        print("PASS  no output on malformed, missing, duplicate, fractional or invented IDs, modified inputs, bad UTF-8, secrets, >120 lines")
        let receipt=try job.finish(ok,home:home)
        precondition(receipt.isCurrent() && receipt.url.lastPathComponent==g.file)
        precondition(receipt.text.contains("〔材料1·行1，材料2·行1〕") && receipt.text.contains("材料1·行3") && receipt.text.contains("材料2　next.md"))
        precondition(receipt.text.components(separatedBy:"整理路线").count==2)
        precondition(receipt.summary=="保留 3 条 · 合并 1 条重复 · 2 个主题")
        var meta=stat();precondition(lstat(receipt.url.path,&meta)==0 && meta.st_mode & 0o777 == 0o600)
        reject(.invalid){try job.finish(ok,home:home)}
        reject(.save){try Receipt.save(home:home,file:g.file,text:"wrong",summary:"wrong")}
        reject(.save){try Receipt.save(home:home,file:"../notallowed.txt",text:"wrong",summary:"wrong")}
        precondition(receipt.isCurrent())
        let final=try [a,b].map{try Data(contentsOf:$0)}
        precondition(initial==final)
        let count=try fm.contentsOfDirectory(atPath:folder.path).count;precondition(count==1)
        try Data("changed".utf8).write(to:receipt.url)
        precondition(!receipt.isCurrent())
        let plain=try start([]);let accepted=try object(Data(plain.input.utf8))
        let source=try object(Data(create.utf8))
        precondition(plain.kind=="write" && accepted.count==1 && accepted["task"] as? String==source["task"] as? String)
        let template=try plain.finish("这是模板",home:home);precondition(template.isCurrent())
        let outside=home.appendingPathComponent("test")
        try fm.createDirectory(at:outside,withIntermediateDirectories:false)
        try fm.createSymbolicLink(at:outside.appendingPathComponent("Instinct"),withDestinationURL:home)
        reject(.save){try Receipt.save(home:outside,file:g.file,text:"wrong",summary:"wrong")}
        print("PASS  one new file, mode 0600, exact saved bytes, provenance, originals preserved, no overwrite or output symlink, plain-text mode")
    }
}
