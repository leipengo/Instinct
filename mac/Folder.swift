import Foundation
import Darwin

/// Observe direct children only. All snapshots contain metadata, never document bodies.
final class FolderWindow {
    private let url:URL
    private let device:dev_t
    private let inode:ino_t
    private var baseline=[String:SourceFile]()
    private(set) var current=[SourceFile]()
    private(set) var revision=0
    private(set) var activity=[[String:Int]]()
    private var previous:TimeInterval=0
    var name:String{url.lastPathComponent}
    init(_ folder:URL)throws{
        guard folder.isFileURL,folder.host==nil || folder.host=="",folder.lastPathComponent.count>0,
              !folder.lastPathComponent.hasPrefix("."),!matches(folder.lastPathComponent,#"[\p{C}\u2028\u2029]"#),
              (try? folder.resourceValues(forKeys:[.volumeIsLocalKey]).volumeIsLocal)==true else{throw TakeError.selection}
        url=folder.standardizedFileURL
        var meta=stat()
        guard lstat(url.path,&meta)==0,meta.st_mode & S_IFMT==S_IFDIR else{throw TakeError.selection}
        device=meta.st_dev;inode=meta.st_ino
    }
    private func directory()throws{
        var metadata=stat()
        guard lstat(url.path,&metadata)==0,metadata.st_mode & S_IFMT==S_IFDIR,
              metadata.st_dev==device,metadata.st_ino==inode else{throw TakeError.changed}
    }
    private func snapshot()throws->[String:SourceFile]{
        try directory()
        var seen=[String:SourceFile]()
        let keys=FileManager.default
        var failed=false
        guard let iterator=keys.enumerator(at:url,includingPropertiesForKeys:[],options:[.skipsSubdirectoryDescendants,.skipsHiddenFiles,.skipsPackageDescendants],errorHandler:{_,_ in failed=true;return false}) else{throw TakeError.changed}
        var count=0
        for case let file as URL in iterator {
            count+=1
            if count>512{throw TakeError.capacity}
            guard file.deletingLastPathComponent().standardizedFileURL.path==url.path,
                  ["txt","md"].contains(file.pathExtension.lowercased()),
                  let item=try? SourceFile(file) else{continue}
            guard seen[item.name]==nil else{throw TakeError.selection}
            seen[item.name]=item
        }
        if failed{throw TakeError.changed}
        try directory()
        return seen
    }
    func begin()throws{
        baseline=try snapshot()
        current=[];activity=[];previous=0;revision+=1
    }
    func pause(){current=[];activity=[];baseline=[:];revision+=1}
    @discardableResult func refresh(now:TimeInterval=ProcessInfo.processInfo.systemUptime,force:Bool=false)throws->Bool{
        guard force || now-previous>=2 else{return false}
        previous=now
        let snapshot=try snapshot()
        let delta=snapshot.values.filter{item in !(baseline[item.name]?.sameVersion(as:item) ?? false)}.sorted{$0.name<$1.name}
        if delta.count>8 || delta.reduce(0,{$0+$1.bytes})>SourceFile.maxBytes ||
           Set(delta.map{$0.name.lowercased()}).count != delta.count{throw TakeError.capacity}
        guard current.count != delta.count || !zip(current,delta).allSatisfy({$0.sameVersion(as:$1)}) else{return false}
        let prior=Dictionary(uniqueKeysWithValues:current.map{($0.name,$0)})
        let changed=delta.filter{item in !(prior[item.name]?.sameVersion(as:item) ?? false)}
        let new=changed.filter{baseline[$0.name]==nil && prior[$0.name]==nil}.count
        if !changed.isEmpty{
            activity.append(["added":new,"updated":changed.count-new])
            if activity.count>8{activity.removeFirst()}
        }
        current=delta;revision+=1;return true
    }
}
