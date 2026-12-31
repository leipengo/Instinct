"""Check OS document delivery in a disposable, invisible application, never an existing personal app."""
from pathlib import Path
import tempfile,plistlib,subprocess,uuid
def build(out,*files):
    subprocess.run(['xcrun','swiftc','-target','arm64-apple-macos13.0','-warnings-as-errors','-swift-version','5',*files,'-o',out],check=True)
with tempfile.TemporaryDirectory(prefix='instinct-handoff-') as d:
    root=Path(d).resolve()
    bundle=root/'Receiver.app';mac=bundle/'Contents/MacOS';mac.mkdir(parents=True)
    (mac.parent/'Info.plist').write_bytes(plistlib.dumps({
       'CFBundleIdentifier':'app.instinct.receiver.'+uuid.uuid4().hex,'CFBundleExecutable':'Receiver','CFBundleName':'Receiver',
       'CFBundlePackageType':'APPL','CFBundleVersion':'1','LSUIElement':True,
       'CFBundleDocumentTypes':[{'CFBundleTypeName':'Test','CFBundleTypeRole':'Viewer','LSHandlerRank':'None','LSItemContentTypes':['public.plain-text','org.openxmlformats.spreadsheetml.sheet']}]}))
    receiver=root/'main.swift'
    receiver.write_text('''import AppKit
class Receiver:NSObject,NSApplicationDelegate {
 func application(_ application:NSApplication,open urls:[URL]){
    let root=Bundle.main.bundleURL.deletingLastPathComponent()
    guard urls.count==1,let file=urls.first,file.deletingLastPathComponent().path==root.appendingPathComponent("Instinct").path,
      ["Instinct-000000000008.txt","Instinct-000000000009.xlsx"].contains(file.lastPathComponent) else{exit(3)}
    do{try Data(contentsOf:file).write(to:root.appendingPathComponent("received."+file.pathExtension),options:.withoutOverwriting)}
    catch{exit(4)}
    if file.pathExtension=="xlsx"{DispatchQueue.main.asyncAfter(deadline:.now()+0.4){NSApp.terminate(nil)}}
 }
}
let app=NSApplication.shared,delegate=Receiver()
app.setActivationPolicy(.accessory);app.delegate=delegate
DispatchQueue.main.asyncAfter(deadline:.now()+12){NSApp.terminate(nil)}
withExtendedLifetime(delegate){app.run()}
''')
    build(mac/'Receiver',receiver)
    subprocess.run(['codesign','--sign','-','--timestamp=none','--force',bundle],check=True)
    receiver.write_text('''import AppKit
let _=NSApplication.shared
NSApp.setActivationPolicy(.accessory)
let home=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let receiver=home.appendingPathComponent("Receiver.app",isDirectory:true)
let parts=URL(fileURLWithPath:CommandLine.arguments[2])
let data=try Workbook.make([["集合","早上集合","行 1"]],parts:parts)
let txt=try Receipt.save(home:home,file:"Instinct-000000000008.txt",text:"合成测试内容",summary:"测试")
let book=try Receipt.save(home:home,file:"Instinct-000000000009.xlsx",text:"早上集合",summary:"测试",binary:data)
func send(_ file:Receipt,_ expected:Data){
  precondition(file.isCurrent())
  Destination.send(file.url,to:receiver,bringForward:false){opened in
    precondition(opened)
    func verify(){
      let delivered=home.appendingPathComponent("received."+file.url.pathExtension)
      if let actual=try? Data(contentsOf:delivered),actual==expected{
        print("PASS  OS receiver returned identical bytes for",file.url.pathExtension)
        if file.url==txt.url{send(book,data)}
        else{
            try! Data("changed".utf8).write(to:txt.url)
            Destination.open(txt,.editor){ok in
              precondition(!ok);print("PASS  replaced output blocked before handoff")
              DispatchQueue.main.asyncAfter(deadline:.now()+0.7){NSApp.terminate(nil)}
            }
        }
      }else{DispatchQueue.main.asyncAfter(deadline:.now()+0.1){verify()}}
    }
    verify()
  }
}
DispatchQueue.main.asyncAfter(deadline:.now()+12){exit(1)}
DispatchQueue.main.async{send(txt,Data(txt.text.utf8))}
NSApp.run()
''')
    build(root/'sender','mac/Client.swift','mac/Takeover.swift','mac/Workbook.swift','mac/Delivery.swift',receiver)
    subprocess.run([root/'sender',root,Path('plugin/lib/book.json').resolve()],check=True,timeout=22)
