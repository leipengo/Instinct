from pathlib import Path
import subprocess,uuid,tempfile,plistlib
def run(*args):subprocess.run(list(map(str,args)),check=True)
def compile(dest,*files):
    run('xcrun','swiftc','-target','arm64-apple-macos13.0','-swift-version','5','-warnings-as-errors',*files,'-o',dest)
with tempfile.TemporaryDirectory() as d:
    d=Path(d);app=d/'Disposable.app';mac=app/'Contents/MacOS';mac.mkdir(parents=True)
    (mac.parent/'Info.plist').write_bytes(plistlib.dumps(dict(CFBundleIdentifier='app.instinct.disposable.'+uuid.uuid4().hex,CFBundleExecutable='Disposable',CFBundleName='Disposable',CFBundlePackageType='APPL',CFBundleVersion='1')))
    (d/'main.swift').write_text('''import AppKit
let app=NSApplication.shared
app.setActivationPolicy(.regular)
let window=NSWindow(contentRect:NSRect(x:12,y:50,width:160,height:48),styleMask:[.titled],backing:.buffered,defer:false)
window.title="Instinct Test"
window.alphaValue=0;window.ignoresMouseEvents=true;window.orderFront(nil)
DispatchQueue.main.asyncAfter(deadline:.now()+1.1){NSApp.terminate(nil)}
app.run()''')
    compile(mac/'Disposable',d/'main.swift')
    run('codesign','--force','--sign','-','--timestamp=none',app)
    compile(d/'test','-D','INSTINCT_DISPOSABLE_TEST','mac/Client.swift','mac/Observation.swift','mac/ActivityWindow.swift','tests/AppSignals.swift')
    run(d/'test',app)
