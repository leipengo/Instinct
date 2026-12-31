import AppKit

enum Destination {
    // No dynamic bundle, command, document path or URI can be supplied by the renderer.
    static func application(_ mode:Delivery)->URL?{
        let candidates:[(String,String)]
        switch mode{
        case .editor:candidates=[("/System/Applications/TextEdit.app","com.apple.TextEdit")]
        case .excel:candidates=[("/Applications/Microsoft Excel.app","com.microsoft.Excel")]
        case .numbers:candidates=[("/Applications/Numbers.app","com.apple.iWork.Numbers")]
        default:return nil
        }
        for (p,identifier) in candidates{
            let url=URL(fileURLWithPath:p,isDirectory:true)
            guard FileManager.default.fileExists(atPath:p),url.resolvingSymlinksInPath().path==url.path,
                  let id=Bundle(url:url)?.bundleIdentifier,id.caseInsensitiveCompare(identifier) == .orderedSame else{continue}
            return url
        }
        return nil
    }
    static var options:[String]{
        ([Delivery.save,.editor,.sheet,.excel,.numbers]).filter{$0 == .save || $0 == .sheet || application($0) != nil}.map{$0.rawValue}
    }
    static func open(_ file:Receipt,_ mode:Delivery,completed:@escaping (Bool)->Void){
        guard file.isCurrent(),file.url.pathExtension==(mode.spreadsheet ? "xlsx":"txt"),
              let url=application(mode) else{completed(false);return}
        #if INSTINCT_TEST
        // The UI harness never launches personal applications.
        completed(false)
        #else
        send(file.url,to:url,bringForward:true,completed:completed)
        #endif
    }
    static func send(_ document:URL,to app:URL,bringForward:Bool,completed:@escaping (Bool)->Void){
        let config=NSWorkspace.OpenConfiguration()
        config.activates=bringForward
        config.addsToRecentItems=false
        NSWorkspace.shared.open([document],withApplicationAt:app,configuration:config){running,error in
            DispatchQueue.main.async{completed(running != nil && error==nil)}
        }
    }
}
