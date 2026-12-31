"""Only the two synthetic, noninteractive test windows can be passed to the test binary."""
import tempfile,subprocess,uuid,plistlib,sys
from pathlib import Path
def build(target,*files):
    subprocess.run(['xcrun','swiftc','-target','arm64-apple-macos13.0','-warnings-as-errors','-swift-version','5',*files,'-o',target],check=True)
with tempfile.TemporaryDirectory(prefix='pair-tests-') as folder:
    d=Path(folder)
    src=d/'main.swift'
    src.write_text('''import AppKit
let app=NSApplication.shared
let active=ProcessInfo.processInfo.beginActivity(options:[.userInitiated],reason:"Disposable UI test")
app.setActivationPolicy(.regular)
let area=NSScreen.main!.visibleFrame
let frame=NSRect(x:area.midX-235,y:area.midY-150,width:470,height:300)
let window=NSWindow(contentRect:frame,styleMask:[.titled,.resizable,.closable,.miniaturizable],backing:.buffered,defer:false)
window.isReleasedWhenClosed=false
window.alphaValue=0;window.ignoresMouseEvents=true;window.orderFront(nil)
window.collectionBehavior=[.ignoresCycle]
DispatchQueue.main.asyncAfter(deadline:.now()+385){NSApp.terminate(nil)}
app.run()''')
    build(d/'demo',src)
    apps=[]
    for n in [1,2]:
        a=d/('Demo'+str(n)+'.app')
        mac=a/'Contents/MacOS';mac.mkdir(parents=True)
        (mac/'demo').write_bytes((d/'demo').read_bytes());(mac/'demo').chmod(0o755)
        (mac.parent/'Info.plist').write_bytes(plistlib.dumps(dict(CFBundleIdentifier='app.instinct.pairtest.'+uuid.uuid4().hex,CFBundleName=a.stem,CFBundleExecutable='demo',CFBundleVersion='1',CFBundlePackageType='APPL')))
        subprocess.run(['codesign','--sign','-','--force','--timestamp=none',a],check=True,stderr=subprocess.DEVNULL)
        apps.append(mac/'demo')
    src.write_text('''import AppKit
let _=NSApplication.shared
NSApp.setActivationPolicy(.accessory)
guard AXIsProcessTrusted() else{print("SKIP macOS permission unavailable");exit(2)}
let ids=CommandLine.arguments.dropFirst().compactMap{Int32($0)}
guard ids.count==2 else{exit(2)}
let until=Date().addingTimeInterval(8)
var pair:WindowPair?
while Date()<until && pair==nil{
   RunLoop.main.run(until:Date().addingTimeInterval(0.15))
   if ids.allSatisfy({NSRunningApplication(processIdentifier:$0)?.bundleIdentifier?.hasPrefix("app.instinct.pairtest.")==true}){
       pair=WindowPair([("测试一",ids[0]),("测试二",ids[1])])
   }
}
guard let p=pair,p.ready else{print("FAIL no eligible test pair");exit(1)}
let other=WindowPair([("测试一",ids[0]),("测试二",ids[1])])
guard p.arrange() else{print("FAIL moving disposable windows");exit(1)}
print("PASS  Two overlapping disposable app windows placed side by side and positions verified")
guard !p.arrange(),other?.arrange()==false,p.restore(),!p.restore() else{print("FAIL restoring or refusing stale operation");exit(1)}
print("PASS  Rejected duplicate and stale operations. Original geometry restored and verified")
''')
    build(d/'test','mac/Pair.swift',src)
    processes=[]
    try:
        for app in apps:processes.append(subprocess.Popen([app],cwd=d,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL))
        ids=[str(p.pid) for p in processes]
        if len(sys.argv)==1:
            subprocess.run([d/'test',*ids],check=True,timeout=21)
        else:
            app=Path(sys.argv[1]).resolve()
            out=Path(sys.argv[2]).resolve()
            assert app.name=='Instinct.app' and plistlib.loads((app/'Contents/Info.plist').read_bytes())['CFBundleIdentifier']=='app.instinct.tray.qa'
            assert out.is_dir() and not list(out.iterdir())
            subprocess.run([app/'Contents/MacOS/Instinct',out,'--pair',*ids,*sys.argv[3:]],check=True,timeout=375 if "--work" in sys.argv else 125)
    finally:
        for proc in processes:
            if proc.poll() is None:proc.terminate()
            proc.wait(timeout=4)
