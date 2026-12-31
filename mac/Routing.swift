import AppKit

enum Handoff {
    static let sample="请帮我做一份摘录模板，把来源、重点和备注分开放。直接在对话里给出可以使用的文字。无需读取本机数据、打开其他工具或发送消息。"
    static func example(_ client:String)->URL?{
        guard let q=sample.addingPercentEncoding(withAllowedCharacters:CharacterSet.alphanumerics.intersection(.init(charactersIn:"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"))) else{return nil}
        switch client{
        case "codex":return URL(string:"codex://threads/new?prompt="+q)
        case "claude":return URL(string:"claude-cli://open?q="+q)
        case "qoder":return URL(string:"qoder://aicoding.aicoding-deeplink/chat?text="+q+"&mode=ask&isNewChat=true")
        case "workbuddy":return URL(string:"workbuddy://home")
        default:return nil
        }
    }
    static func thread(_ id:String?)->URL?{
        guard let value=id,let uuid=UUID(uuidString:value),uuid.uuidString.lowercased()==value.lowercased() else{return nil}
        return URL(string:"codex://threads/"+uuid.uuidString.lowercased())
    }
    static func front(_ app:URL?){
        guard let app=app else{return}
        #if !INSTINCT_TEST
        NSWorkspace.shared.openApplication(at:app,configuration:.init())
        #endif
    }
    static func route(_ target:URL,_ client:String,_ app:URL?,completion:@escaping(Bool)->Void){
        #if INSTINCT_TEST
        testHandoff(client,target);completion(true)
        #else
        if client=="claude",target==example(client){
            completion(NSWorkspace.shared.open(target));return
        }
        guard let app=app else{completion(false);return}
        if client=="workbuddy",target==example(client) {
            let board=NSPasteboard.general;board.clearContents()
            guard board.setString(sample,forType:.string) else{completion(false);return}
        }
        NSWorkspace.shared.open([target],withApplicationAt:app,configuration:.init()){running,err in
            DispatchQueue.main.async{completion(running != nil && err==nil)}
        }
        #endif
    }
    static func locate(_ value:Receipt)->Bool{
        guard value.isCurrent() else{return false}
        #if INSTINCT_TEST
        testHandoff("file",value.url)
        #else
        NSWorkspace.shared.activateFileViewerSelecting([value.url])
        #endif
        return true
    }
}
