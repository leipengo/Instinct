import AppKit
import ApplicationServices

// No titles or contents. Inspect only the two most recent distinct foreground apps.
// Do not request system access. A missing permission removes this capability.
private final class MovableWindow {
    let pid:pid_t
    let running:NSRunningApplication
    let element:AXUIElement
    let original:CGRect
    let screen:NSScreen
    let usable:CGRect
    static func attribute(_ target:AXUIElement,_ key:String)->CFTypeRef?{
        var value:CFTypeRef?
        let status=AXUIElementCopyAttributeValue(target,key as CFString,&value)
        guard status == .success else{return nil}
        return value
    }
    static func bounds(_ w:AXUIElement)->CGRect?{
        guard let p=attribute(w,kAXPositionAttribute),let s=attribute(w,kAXSizeAttribute),
              CFGetTypeID(p)==AXValueGetTypeID(),CFGetTypeID(s)==AXValueGetTypeID() else{return nil}
        var origin=CGPoint.zero,size=CGSize.zero
        guard AXValueGetValue(p as! AXValue,.cgPoint,&origin),AXValueGetValue(s as! AXValue,.cgSize,&size),
              size.width>0,size.height>0 else{return nil}
        return CGRect(origin:origin,size:size)
    }
    static func mainWindow(_ pid:pid_t)->AXUIElement?{
        let target=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(target,0.45)
        guard let windows=attribute(target,kAXWindowsAttribute) as? [AXUIElement],windows.count==1,
              let w=windows.first else{return nil}
        AXUIElementSetMessagingTimeout(w,0.45)
        guard attribute(w,kAXSubroleAttribute) as? String==kAXStandardWindowSubrole,
              attribute(w,kAXMinimizedAttribute) as? Bool==false,
              attribute(w,"AXFullScreen") as? Bool != true else{return nil}
        var movable=DarwinBoolean(false),sizable=DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(w,kAXPositionAttribute as CFString,&movable) == .success,movable.boolValue,
              AXUIElementIsAttributeSettable(w,kAXSizeAttribute as CFString,&sizable) == .success,sizable.boolValue else{return nil}
        return w
    }
    static func flipped(_ frame:CGRect)->CGRect{
        var result=frame
        result.origin.y=(NSScreen.screens.first?.frame.maxY ?? 0)-frame.maxY
        return result
    }
    init?(_ id:pid_t){
        guard id>1,id != getpid(),let app=NSRunningApplication(processIdentifier:id),
              !app.isTerminated,!app.isHidden,app.activationPolicy == .regular,
              let w=Self.mainWindow(id),let frame=Self.bounds(w),
              let monitor=NSScreen.screens.first(where:{Self.flipped($0.frame).insetBy(dx:-2,dy:-2).contains(frame)}) else{return nil}
        pid=id;running=app;element=w;original=frame;screen=monitor;usable=Self.flipped(monitor.visibleFrame).integral
    }
    func frame()->CGRect?{
        guard !running.isTerminated,!running.isHidden,let now=Self.mainWindow(pid),CFEqual(element,now),
              NSScreen.screens.contains(screen),Self.flipped(screen.visibleFrame).integral==usable else{return nil}
        return Self.bounds(now)
    }
    func move(_ to:CGRect,from before:CGRect)->Bool{
        guard frame()==before else{return false}
        func position(_ p:CGPoint)->Bool{
            var origin=p
            guard let value=AXValueCreate(.cgPoint,&origin) else{return false}
            return AXUIElementSetAttributeValue(element,kAXPositionAttribute as CFString,value) == .success
        }
        func size(_ s:CGSize)->Bool{
            var bounds=s
            guard let value=AXValueCreate(.cgSize,&bounds) else{return false}
            return AXUIElementSetAttributeValue(element,kAXSizeAttribute as CFString,value) == .success
        }
        if before.width>to.width || before.height>to.height{
            guard size(CGSize(width:min(before.width,to.width),height:min(before.height,to.height))) else{return false}
        }
        guard position(to.origin),size(to.size) else{return false}
        if let f=frame(),f.origin != to.origin,abs(f.minX-to.minX)<=2,abs(f.minY-to.minY)<=2{_ = position(to.origin)}
        guard let after=frame() else{return false}
        return abs(after.minX-to.minX)<=2 && abs(after.minY-to.minY)<=2 && abs(after.width-to.width)<=2 && abs(after.height-to.height)<=2
    }
}
final class WindowPair {
    let labels:[String]
    private let windows:[MovableWindow]
    private let original:[CGRect],dest:[CGRect]
    private var placed:[CGRect]?
    private var used=false
    static func prepare(_ items:[(String,pid_t)])->WindowPair?{
        guard items.count==2,AXIsProcessTrusted() else{return nil}
        // The window server can be between frames as an application comes to the front.
        // One bounded recheck is read-only. Never retry a move or a restore.
        let start=ProcessInfo.processInfo.systemUptime
        if let pair=WindowPair(items){return pair}
        guard ProcessInfo.processInfo.systemUptime-start<0.18 else{return nil}
        return WindowPair(items)
    }
    init?(_ items:[(String,pid_t)]){
        guard items.count==2,items[0].0 != items[1].0,items[0].1 != items[1].1,
              !items.contains(where:{$0.0.hasPrefix("其他应用 ")}),
              AXIsProcessTrusted(),let a=MovableWindow(items[0].1),let b=MovableWindow(items[1].1),
              a.screen==b.screen,a.usable.width>=960,a.usable.height>=560 else{return nil}
        let space=a.usable.insetBy(dx:8,dy:8)
        let width=floor((space.width-8)/2)
        let lhs=CGRect(x:space.minX,y:space.minY,width:width,height:space.height)
        let rhs=CGRect(x:lhs.maxX+8,y:space.minY,width:width,height:space.height)
        guard a.original.intersects(b.original) else{return nil}
        windows=[a,b];labels=items.map{$0.0};original=[a.original,b.original];dest=[lhs,rhs]
    }
    private func match(_ rects:[CGRect])->Bool{
        windows.indices.allSatisfy{windows[$0].frame()==rects[$0]}
    }
    var ready:Bool{!used && match(original)}
    // Undo only a verified change we made. A frame changed by the user never
    // becomes a rollback target, including a change between the two calls.
    private func apply(_ to:[CGRect],rollback:[CGRect],separate:Bool=false)->[CGRect]?{
        guard match(rollback) else{return nil}
        var written=[CGRect]()
        func rollbackOwnMoves(){
            for j in written.indices.reversed(){
                _=windows[j].move(rollback[j],from:written[j])
            }
        }
        for i in windows.indices{
            guard windows[i].frame()==rollback[i] else{rollbackOwnMoves();return nil}
            let ok=windows[i].move(to[i],from:rollback[i])
            guard let frame=windows[i].frame() else{rollbackOwnMoves();return nil}
            let close=abs(frame.minX-to[i].minX)<=2 && abs(frame.minY-to[i].minY)<=2 &&
                      abs(frame.width-to[i].width)<=2 && abs(frame.height-to[i].height)<=2
            if !ok || !close{
                let size=CGSize(width:min(rollback[i].width,to[i].width),height:min(rollback[i].height,to[i].height))
                if close || frame==CGRect(origin:rollback[i].origin,size:size) || frame==CGRect(origin:to[i].origin,size:size){
                    if frame != rollback[i]{written.append(frame)}
                }
                rollbackOwnMoves();return nil
            }
            written.append(frame)
        }
        guard match(written),!separate || !written[0].intersects(written[1]) else{rollbackOwnMoves();return nil}
        return written
    }
    func arrange()->Bool{
        guard ready else{return false}
        used=true
        placed=apply(dest,rollback:original,separate:true)
        return placed != nil
    }
    func restore()->Bool{
        guard let last=placed else{return false}
        placed=nil
        return apply(original,rollback:last) != nil
    }
}
