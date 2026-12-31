import Foundation

@main struct FolderTests {
    static func main()throws{
        let home=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let parts=URL(fileURLWithPath:CommandLine.arguments[2])
        let fm=FileManager.default
        let root=home.appendingPathComponent("样例",isDirectory:true)
        let sub=root.appendingPathComponent("sub",isDirectory:true)
        try fm.createDirectory(at:sub,withIntermediateDirectories:true)
        func write(_ file:String,_ text:String)throws{try Data(text.utf8).write(to:root.appendingPathComponent(file),options:.atomic)}
        try write("不会入选.txt","早于开始")
        try write("shared.md","修改之前")
        let window=try FolderWindow(root)
        try window.begin()
        try write(".hidden.txt","hidden")
        try write("sub/child.md","child")
        try write("excluded.rtf","skip")
        try fm.createSymbolicLink(at:root.appendingPathComponent("link.txt"),withDestinationURL:root.appendingPathComponent("shared.md"))
        try window.refresh(force:true);precondition(window.current.isEmpty)
        try write("new.txt","旅途说明\n=2+3\n茶水 & <点心>\n原样 _x0041_")
        try write("shared.md","茶水 & <点心>\n10:30 集合")
        try window.refresh(force:true)
        let version=window.revision
        precondition(window.activity==[["added":1,"updated":1]])
        precondition(window.current.map{$0.name}==["new.txt","shared.md"])
        try window.refresh(force:true);precondition(version==window.revision)
        let plan=#"{"decision":"suggest","action":"organize","activity":"你似乎在整理多份文字","evidence":"两份材料发生变化","task":"合并去重并按主题整理所选文字"}"#
        let model=#"{"groups":[{"title":"出行准备","ids":[1,3,5]},{"title":"原样文字","ids":[2,4]}]}"#
        let issue=try Grant(plan,key:2,client:"codex",files:window.current,delivery:.excel)
        let ticket:Map=["cmd":"take","key":3,"proposal":2,"client":"codex","ticket":issue.token]
        precondition(issue.file.hasSuffix(".xlsx") && issue.publicView["route"] as? String=="excel")
        var forged=ticket;forged["route"]="editor"
        precondition((try? issue.accept(forged,active:"codex"))==nil)
        let job=try issue.accept(ticket,active:"codex")
        precondition(!job.input.contains("new.txt") && !job.input.contains("shared.md"))
        let result=try job.finish(model,home:home,parts:parts)
        precondition(result.isCurrent() && result.text.contains("材料2·行1"))
        print("PASS  live folder creation and replacement, ignores hidden / nested / link / unchanged, stable scope, verified XLSX, no filename in model input")
        window.pause();precondition(window.activity.isEmpty)
        try write("paused.txt","不能传输的测试数据")
        try window.begin();try window.refresh(force:true);precondition(window.current.isEmpty)
        try write("resume.txt","恢复之后");try window.refresh(force:true);precondition(window.current.count==1)
        try fm.removeItem(at:root.appendingPathComponent("resume.txt"));try window.refresh(force:true);precondition(window.current.isEmpty)
        for i in 1...9{try write("file\(i).txt","测试")}
        do{try window.refresh(force:true);fatalError("over capacity")}catch TakeError.capacity{}
        try fm.moveItem(at:root,to:home.appendingPathComponent("previous"))
        try fm.createDirectory(at:root,withIntermediateDirectories:false)
        do{try window.refresh(force:true);fatalError("folder replaced")}catch TakeError.changed{}
        print("PASS  pause/resume, deleted file, batch limit and replaced folder rejected")
    }
}
