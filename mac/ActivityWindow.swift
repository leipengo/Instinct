import Foundation

// Accept a cumulative system count only at the edges of a fully eligible window.
// No key, device, timestamp or numerical count ever leaves this accumulator.
struct ActivityWindow {
    private var start: TimeInterval?
    private var initial: UInt32 = 0
    private var previousCheck: TimeInterval?
    static let span: TimeInterval = 15

    mutating func invalidate() {
        start = nil
        initial = 0
        previousCheck = nil
    }
    mutating func check(at now: TimeInterval, eligible: Bool, total: () -> UInt32) -> Bool? {
        guard eligible else { invalidate(); return nil }
        if let last = previousCheck, now < last || now - last > 2.5 { invalidate() }
        previousCheck = now
        guard let since = start else {
            start = now
            initial = total()
            return nil
        }
        guard now - since >= Self.span else { return nil }
        let end = total()
        defer { start = now; initial = end }
        // A counter reset or overflow cannot establish anything about the window.
        return end >= initial ? end != initial : nil
    }
}

import ApplicationServices

// One local comparison, no window title, identifier, geometry or text in the event.
struct ForegroundWindowActivity {
    private var previous:AXUIElement?
    private var bounds:CGRect?
    private var checked:TimeInterval?
    mutating func reset(){previous=nil;bounds=nil;checked=nil}
    static func changes(same:Bool,before:CGRect,after:CGRect)->[String]{
        if !same{return ["switchWindow"]}
        var ops=[String]()
        if before.origin != after.origin{ops.append("moveWindow")}
        if before.size != after.size{ops.append("resizeWindow")}
        return ops
    }
    private static func read(_ element:AXUIElement,_ key:String)->CFTypeRef?{
        var result:CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,key as CFString,&result) == .success else{return nil}
        return result
    }
    mutating func sample(_ pid:pid_t,at now:TimeInterval)->[String]{
        if let last=checked,now>=last,now-last<0.96{return []}
        if let last=checked,now<last || now-last>2.5{reset()}
        checked=now
        guard pid>1,pid != getpid(),AXIsProcessTrusted() else{previous=nil;bounds=nil;return []}
        let app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.06)
        guard let obj=Self.read(app,kAXFocusedWindowAttribute),CFGetTypeID(obj)==AXUIElementGetTypeID() else{
            previous=nil;bounds=nil;return []
        }
        let front=obj as! AXUIElement
        AXUIElementSetMessagingTimeout(front,0.06)
        var origin=CGPoint.zero,size=CGSize.zero
        guard Self.read(front,kAXSubroleAttribute) as? String==kAXStandardWindowSubrole,
              let p=Self.read(front,kAXPositionAttribute),let s=Self.read(front,kAXSizeAttribute),
              CFGetTypeID(p)==AXValueGetTypeID(),CFGetTypeID(s)==AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue,.cgPoint,&origin),AXValueGetValue(s as! AXValue,.cgSize,&size),
              size.width>0,size.height>0 else{previous=nil;bounds=nil;return []}
        let current=CGRect(origin:origin,size:size)
        defer{previous=front;bounds=current}
        guard let old=previous,let rect=bounds else{return []}
        return Self.changes(same:CFEqual(old,front),before:rect,after:current)
    }
}
