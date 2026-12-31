import Foundation

@main struct ActivityWindowTests {
    static func main() {
        var interval = ActivityWindow()
        var calls = 0
        var count: UInt32 = 352
        func total() -> UInt32 { calls += 1; return count }
        func check(_ t: Int, _ eligible: Bool = true) -> Bool? {
            interval.check(at: Double(t), eligible: eligible, total: total)
        }
        for t in 0...20 { precondition(check(t, false) == nil) }
        precondition(calls == 0)
        for t in 21...35 { precondition(check(t) == nil) }
        precondition(calls == 1)
        count += 5
        precondition(check(36) == true && calls == 2)
        for t in 37...50 { precondition(check(t) == nil) }
        precondition(check(51) == false && calls == 3)
        // Protected input or focus break: discard all incomplete intervals.
        count += 9
        precondition(check(52, false) == nil && calls == 3)
        for t in 53...65 { precondition(check(t) == nil) }
        interval.invalidate()
        for t in 66...80 { precondition(check(t) == nil) }
        precondition(check(81) == false && calls == 6)
        count = 0
        for t in 82...96 { precondition(check(t) == nil) }
        count += 1
        precondition(check(112) == nil)
        for t in 113...126 { precondition(check(t) == nil) }
        precondition(check(127) == false)
        precondition(check(126) == nil)
        let a=CGRect(x:0,y:10,width:100,height:100)
        let b=CGRect(x:5,y:10,width:130,height:100)
        let compare=ForegroundWindowActivity.changes
        precondition(compare(false,a,b)==["switchWindow"])
        precondition(compare(true,a,b)==["moveWindow","resizeWindow"])
        precondition(compare(true,a,a)==[])
        print("PASS  Same app window switch, movement and resize report categories only.")
        print("Swift windows passed: opt-out, edge-only calls, active, quiet, protected input, focus switch, counter reset, stalled clock, time rollback.")
    }
}
