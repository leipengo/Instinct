"""Build a native menu bar app and an optionally packaged disk image."""
from pathlib import Path
from render import build,root
import book
import argparse,subprocess,shutil,plistlib,tempfile
def run(*args):
    subprocess.run([str(a) for a in args],check=True)
def app_at(directory,qa=None):
    app=directory/'Instinct.app'
    content=app/'Contents'
    resources=content/'Resources'
    exe=content/'MacOS/Instinct'
    exe.parent.mkdir(parents=True,exist_ok=True)
    resources.mkdir(exist_ok=True,parents=True)
    options=['-swift-version','5','-warnings-as-errors','-Osize','-target','arm64-apple-macos13.0']
    sources=sorted((root/'mac').glob('*.swift'))
    if qa:
        options+=['-D','INSTINCT_TEST']
        sources.append(Path(qa).resolve())
    run('xcrun','swiftc',*options,*[p.relative_to(root) if p.is_relative_to(root) else p for p in sources],'-o',exe)
    run('strip','-x',exe)
    build('mac',resources/'card.html')
    book.build(resources/'book.json')
    for icon in ['trayTemplate.png','icon.icns']:shutil.copyfile(root/'assets'/icon,resources/icon)
    shutil.copyfile(root/'tools/clients.json',resources/'clients.json')
    shutil.copyfile(root/'LICENSE',resources/'LICENSE.txt')
    info=dict(CFBundleIdentifier='app.instinct.tray.qa' if qa else 'app.instinct.tray',
            CFBundleDisplayName='Instinct',CFBundleName='Instinct',CFBundleExecutable='Instinct',
            CFBundleVersion='9',CFBundleShortVersionString='0.9.0',CFBundlePackageType='APPL',
            CFBundleIconFile='icon.icns',LSMinimumSystemVersion='13.0',LSUIElement=True,
            NSPrincipalClass='NSApplication',NSHighResolutionCapable=True,CFBundleDevelopmentRegion='zh_CN',
            NSHumanReadableCopyright='Copyright © 2026 Bravo Lei. MIT License.')
    (content/'Info.plist').write_bytes(plistlib.dumps(info))
    run('plutil','-lint',content/'Info.plist')
    run('codesign','--force','--sign','-','--timestamp=none','--options','runtime',app)
    run('codesign','--verify','--strict','--deep',app)
    return app
def release(folder):
    with tempfile.TemporaryDirectory() as tmp:
        base=Path(tmp)
        vol=base/'image'
        app_at(vol)
        (vol/'Applications').symlink_to('/Applications',target_is_directory=True)
        dmg=base/'Instinct-macOS.dmg'
        run('hdiutil','create','-volname','Instinct 0.9','-fs','HFS+','-format','UDZO','-srcfolder',vol,dmg)
        run('hdiutil','verify',dmg)
        folder.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(dmg,folder/dmg.name)
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('out',type=Path)
    parser.add_argument('--test-harness',type=Path)
    a=parser.parse_args()
    if a.test_harness:app_at(a.out.resolve(),a.test_harness)
    else:release(a.out.resolve())
