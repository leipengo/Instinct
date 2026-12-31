import Foundation
import Darwin
import CoreFoundation

enum TakeError:String,Error { case capacity, selection, changed, sensitive, format, save, invalid }

private func checked(_ value:Bool,_ error:TakeError = .invalid)throws{if !value{throw error}}
private func invalidCharacters(_ s:String)->Bool{
    matches(s,#"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f\u202a-\u202e\u2066-\u2069]"#)
}
private func sensitiveString(_ text:String)->Bool{
    matches(text,#"(?i)(?:-----BEGIN [A-Z ]*PRIVATE KEY|(?:sk-(?:proj-)?|ghp_|Bearer\s+)[a-z0-9_.-]{12,}|(?:password|api[_-]?key|secret|access[_-]?token|密码|密钥|令牌)\s*[=:：]\s*\S+)"#)
}

/// A local picker selection binds file identity, modification time and size. No bytes
/// are read until the visible offer is accepted. Paths never cross the model boundary.
struct SourceFile {
    static let maxBytes=12288
    let url:URL
    let name:String
    private let version:stat
    var bytes:Int{Int(version.st_size)}
    init(_ candidate:URL)throws {
        guard candidate.isFileURL,candidate.host==nil || candidate.host=="" else{throw TakeError.selection}
        let path=candidate.standardizedFileURL
        let base=path.lastPathComponent
        guard ["txt","md"].contains(path.pathExtension.lowercased()),!base.hasPrefix("."),base.utf16.count<=95,
              !invalidCharacters(base),!matches(base,#"[\r\n\t\\\u200b-\u200f\u2028\u2029]"#),!sensitiveString(base),
              (try? path.resourceValues(forKeys:[.volumeIsLocalKey]).volumeIsLocal)==true else{throw TakeError.selection}
        var meta=stat()
        guard lstat(path.path,&meta)==0,meta.st_mode & S_IFMT == S_IFREG,meta.st_nlink==1,meta.st_flags & UInt32(UF_HIDDEN)==0,meta.st_size>0,
              meta.st_size<=SourceFile.maxBytes else{throw TakeError.selection}
        url=path;name=base;version=meta
    }
    static func select(_ urls:[URL])throws->[SourceFile]{
        guard (1...8).contains(urls.count) else{throw TakeError.selection}
        let items=try urls.map{try SourceFile($0)}
        try checked(items.reduce(0){$0+$1.bytes}<=maxBytes && Set(items.map{$0.name.lowercased()}).count==items.count,.selection)
        return items
    }
    private func same(_ info:stat)->Bool {
        info.st_dev==version.st_dev && info.st_ino==version.st_ino && info.st_size==version.st_size &&
        info.st_nlink==1 && info.st_mode & S_IFMT == S_IFREG &&
        info.st_mtimespec.tv_sec==version.st_mtimespec.tv_sec && info.st_mtimespec.tv_nsec==version.st_mtimespec.tv_nsec &&
        info.st_ctimespec.tv_sec==version.st_ctimespec.tv_sec && info.st_ctimespec.tv_nsec==version.st_ctimespec.tv_nsec
    }
    func sameVersion(as other:SourceFile)->Bool{name==other.name && same(other.version)}
    func requireUnchanged()throws{
        var info=stat()
        try checked(lstat(url.path,&info)==0 && same(info),.changed)
    }
    func read()throws->String{
        try requireUnchanged()
        let fd=Darwin.open(url.path,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC)
        guard fd>=0 else{throw TakeError.changed}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer{try? handle.close()}
        var before=stat(),after=stat()
        guard fstat(fd,&before)==0,same(before),let bytes=try? handle.read(upToCount:self.bytes+1),
            bytes.count==self.bytes,fstat(fd,&after)==0,same(after) else{throw TakeError.changed}
        try requireUnchanged()
        guard var s=String(data:bytes,encoding:.utf8),!invalidCharacters(s) else{throw TakeError.format}
        if s.hasPrefix("\u{feff}"){s.removeFirst()}
        try checked(!sensitiveString(s),.sensitive)
        return s
    }
}
struct Paragraphs {
    let originals:[String]
    let references:[[String]]
    let total:Int
    init(files:[SourceFile])throws{
        var rows=[String](),refs=[[String]](),map=[Data:Int](),count=0
        for (i,file) in files.enumerated(){
            let s=try file.read()
            var lines=0
            for (n,segment) in s.components(separatedBy:"\r\n").joined(separator:"\n").replacingOccurrences(of:"\r",with:"\n").components(separatedBy:"\n").enumerated(){
                let line=segment.trimmingCharacters(in:.whitespaces)
                if line.isEmpty{continue}
                let data=Data(line.utf8)
                let idx=map[data] ?? rows.count
                if idx==rows.count{map[data]=idx;rows.append(line);refs.append([])}
                refs[idx].append("材料\(i+1)·行\(n+1)")
                lines+=1;count+=1
                try checked(count<=120,.format)
            }
            try checked(lines>0,.format)
        }
        try checked(!rows.isEmpty,.format);originals=rows;references=refs;total=count
    }
    func payload()throws->String{
        let list=originals.enumerated().map{["id":$0.offset+1,"text":$0.element] as Map}
        let json=try JSONSerialization.data(withJSONObject:list,options:[.withoutEscapingSlashes,.sortedKeys])
        guard json.count<=27000,let out=String(data:json,encoding:.utf8),out.utf16.count<=20000 else{throw TakeError.format}
        return out
    }
    func render(_ reply:String,names:[String])throws->(String,String,[[String]]){
        guard let raw=try? object(Data(reply.utf8)) else{throw TakeError.invalid}
        guard raw.count==1,let groups=raw["groups"] as? [Map],(1...8).contains(groups.count) else{throw TakeError.invalid}
        var cells=[[String]]()
        var seen=Set<Int>(),headings=Set<String>(),lines=[String]()
        for group in groups{
            guard group.count==2,let title=group["title"] as? String,title.utf16.count<=22,
               title.trimmingCharacters(in:.whitespaces).count>=2,
               matches(title,#"^[\p{L}\p{N}、 ]{2,22}\z"#),headings.insert(title).inserted,
               let ids=group["ids"] as? [NSNumber],!ids.isEmpty else{throw TakeError.invalid}
            lines += ["【"+title+"】"]
            for number in ids{
                let id=number.intValue
                guard CFGetTypeID(number) != CFBooleanGetTypeID(),
                      ["q","i","s","l"].contains(String(cString:number.objCType)),
                      id>0,id<=originals.count,seen.insert(id).inserted else{throw TakeError.invalid}
                let locations=references[id-1].map{row->String in
                    let split=row.components(separatedBy:"·行")
                    guard split.count==2,let i=Int(split[0].dropFirst(2)),i>0,i<=names.count else{return row}
                    return names[i-1]+" · 行 "+split[1]
                }
                cells.append([title,originals[id-1],locations.joined(separator:"\n")])
                lines.append(originals[id-1])
                lines.append("〔"+references[id-1].joined(separator:"，")+"〕")
            }
            lines.append("")
        }
        try checked(seen.count==originals.count)
        let summary="保留 \(originals.count) 条 · 合并 \(total-originals.count) 条重复 · \(groups.count) 个主题"
        return (lines.joined(separator:"\n").trimmingCharacters(in:.whitespacesAndNewlines),summary,cells)
    }
}

/// Only this type can publish a result. No path comes from the model or the renderer.
struct Receipt {
    let url:URL
    let text:String
    let summary:String
    private let bytes:Data
    func message()->Map{["text":text,"file":url.lastPathComponent,"summary":summary,"verified":true]}
    func isCurrent()->Bool{
        var info=stat()
        guard lstat(url.path,&info)==0,info.st_mode & S_IFMT == S_IFREG,info.st_nlink==1,
              info.st_size==bytes.count else{return false}
        let fd=Darwin.open(url.path,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC)
        if fd<0{return false}
        let h=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer{try? h.close()}
        var actual=stat()
        guard fstat(fd,&actual)==0,actual.st_dev==info.st_dev,actual.st_ino==info.st_ino else{return false}
        return (try? h.read(upToCount:bytes.count+1))==bytes
    }
    static func save(home:URL,file:String,text:String,summary:String,binary:Data?=nil)throws->Receipt{
        let folder=home.appendingPathComponent("Instinct",isDirectory:true)
        let bytes=binary ?? Data(text.utf8)
        guard matches(file,#"^Instinct-[a-f0-9]{12}\.(txt|xlsx)\z"#),file.hasSuffix(".xlsx")==((binary != nil)),
              !bytes.isEmpty,bytes.count<=524288,text.utf8.count<=65536 else{throw TakeError.save}
        guard mkdir(folder.path,0o700)==0 || errno==EEXIST else{throw TakeError.save}
        let dir=Darwin.open(folder.path,O_DIRECTORY|O_RDONLY|O_NOFOLLOW|O_CLOEXEC)
        guard dir>=0 else{throw TakeError.save}
        defer{Darwin.close(dir)}
        var info=stat()
        guard fstat(dir,&info)==0,info.st_uid==getuid(),info.st_mode & 0o022==0 else{throw TakeError.save}
        let fd=openat(dir,file,O_CREAT|O_EXCL|O_RDWR|O_NOFOLLOW|O_CLOEXEC,0o600)
        guard fd>=0 else{throw TakeError.save}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer{try? handle.close()}
        var saved=stat()
        do{
            try checked(fstat(fd,&saved)==0,.save)
            try handle.write(contentsOf:bytes);try handle.synchronize();try handle.seek(toOffset:0)
            let result=Receipt(url:folder.appendingPathComponent(file),text:text,summary:summary,bytes:bytes)
            guard try handle.read(upToCount:bytes.count+1)==bytes,
                  result.isCurrent() else{throw TakeError.save}
            return result
        }catch{
            var pending=stat()
            if fstatat(dir,file,&pending,AT_SYMLINK_NOFOLLOW)==0 && saved.st_dev==pending.st_dev && saved.st_ino==pending.st_ino{
                _=unlinkat(dir,file,0)
            }
            throw TakeError.save
        }
    }
}

/// One short-lived proposal, scoped to a client and a fixed list of selected inputs.
/// Called only from the serial UI loop. Consuming it is irreversible even on error.
enum Delivery:String {
    case save,editor,sheet,excel,numbers
    var spreadsheet:Bool{self == .sheet || self == .excel || self == .numbers}
}
final class Grant {
    let client:String
    let key:Int
    let token=UUID().uuidString
    let file:String
    let delivery:Delivery
    let ttl:TimeInterval
    let action:String
    let pair:[String]
    let files:[SourceFile]
    private let raw:String
    private var used=false
    init(_ text:String,key:Int,client:String,files:[SourceFile],delivery:Delivery = .save,pair:[String]=[],now:TimeInterval=ProcessInfo.processInfo.systemUptime)throws{
        let proposal=try object(Data(text.utf8))
        self.pair=pair
        let layout = !pair.isEmpty
        guard !layout || (pair.count==2 && pair[0] != pair[1] && files.isEmpty && delivery == .save &&
            proposal["task"] as? String=="把两个窗口并排放好") else{throw TakeError.invalid}
        let expected=layout ? "arrange":files.isEmpty ? "create":"organize"
        guard !delivery.spreadsheet || !files.isEmpty,key>0,Clients.ids.contains(client),
          Set(proposal.keys)==["decision","action","activity","task","evidence"],proposal["decision"] as? String=="suggest",
          proposal["action"] as? String==expected,
          ["activity","task","evidence"].allSatisfy({ k in
            guard let s=proposal[k] as? String else{return false}
            return (2...78).contains(s.utf16.count) && !invalidCharacters(s) && !sensitiveString(s)
          }),expected != "organize" || proposal["task"] as? String=="合并去重并按主题整理所选文字" else{throw TakeError.invalid}
        self.delivery=delivery
        file="Instinct-"+UUID().uuidString.lowercased().suffix(12)+(delivery.spreadsheet ? ".xlsx":".txt")
        self.client=client;self.key=key;self.files=files;self.raw=String(decoding:try JSONSerialization.data(withJSONObject:["task":proposal["task"] as! String]),as:UTF8.self);self.action=expected;self.ttl=now+90
    }
    var publicView:Map{
        if action=="arrange"{return ["client":client,"ticket":token,"action":action,"pair":pair]}
        return ["client":client,"ticket":token,"action":action,"file":file,"route":delivery.rawValue,"names":files.map{$0.name}]}
    private func claim(_ msg:Map,active:String,now:TimeInterval)throws{
        guard !used,now<ttl,active==client,msg["client"] as? String==client,msg["ticket"] as? String==token,
              msg["proposal"] as? Int==key,Set(msg.keys)==["cmd","key","proposal","client","ticket"],
              msg["cmd"] as? String=="take",let next=msg["key"] as? Int,next>key else{throw TakeError.invalid}
        used=true
    }
    func acceptLayout(_ msg:Map,active:String,pair:[String],now:TimeInterval=ProcessInfo.processInfo.systemUptime)throws{
        guard action=="arrange",pair==self.pair else{throw TakeError.invalid}
        try claim(msg,active:active,now:now)
    }
    func accept(_ msg:Map,active:String,now:TimeInterval=ProcessInfo.processInfo.systemUptime)throws->Job{
        guard action != "arrange" else{throw TakeError.invalid}
        try claim(msg,active:active,now:now)
        let paragraphs=try files.isEmpty ? nil : Paragraphs(files:files)
        let input=try paragraphs?.payload() ?? raw
        return Job(kind:files.isEmpty ? "write":"organize",input:input,paragraphs:paragraphs,files:files,file:file,delivery:delivery)
    }
}
final class Job {
    let kind:String,input:String,paragraphs:Paragraphs?,files:[SourceFile],file:String
    let delivery:Delivery
    private var complete=false
    fileprivate init(kind:String,input:String,paragraphs:Paragraphs?,files:[SourceFile],file:String,delivery:Delivery){
        self.delivery=delivery
        self.kind=kind;self.input=input;self.paragraphs=paragraphs;self.files=files;self.file=file
    }
    func finish(_ response:String,home:URL,parts:URL?=nil)throws->Receipt{
        try checked(!complete);complete=true
        for source in files{try source.requireUnchanged()}
        var text:String,summary:String,binary:Data?
        if let paragraphs=paragraphs{
            let result=try paragraphs.render(response,names:files.map{$0.name})
            if delivery.spreadsheet{binary=try Workbook.make(result.2,parts:parts)}
            summary=result.1
            let sources=files.enumerated().map{"材料\($0.offset+1)　"+$0.element.name}.joined(separator:"\n")
            text=result.0+"\n\n【来源】\n"+sources
        }else{
            text=response.trimmingCharacters(in:.whitespacesAndNewlines)
            try checked(!text.isEmpty && !invalidCharacters(text) && !sensitiveString(text) && text.utf16.count<=10000)
            summary="新建 1 份文本"
        }
        return try Receipt.save(home:home,file:file,text:text,summary:summary,binary:binary)
    }
}
