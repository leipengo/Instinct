"""Cross build an x64 .NET 4.8 application. No Python or PowerShell on user machines."""
from render import root,build
import book
from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
import os,tempfile,shutil,subprocess,sys,hashlib,urllib.request,struct
packs={'framework':('microsoft.netframework.referenceassemblies.net48','1.0.3','8a7e348538e7eb91351696911689f49e3d4f63f8bab517432bbe159b8b1104a2'),
'webview':('microsoft.web.webview2','1.0.3650.58','911a472128c82ac8baa0c486c23342cc9dd6e7dc50d754e676726642ca065c60')}
def fetch(cache,folder):
    for dest,(name,version,expected) in packs.items():
        file=cache/(name+'.'+version+'.nupkg')
        if not file.is_file():
            cache.mkdir(exist_ok=True,parents=True)
            with urllib.request.urlopen('https://api.nuget.org/v3-flatcontainer/'+name+'/'+version+'/'+file.name,timeout=90) as remote:
                raw=remote.read()
            if hashlib.sha256(raw).hexdigest()!=expected:raise ValueError('Unexpected package '+name)
            file.write_bytes(raw)
        if hashlib.sha256(file.read_bytes()).hexdigest()!=expected:raise ValueError('Unexpected package '+name)
        with ZipFile(file) as z:z.extractall(folder/dest)
def compile_to(target,cache,pwsh):
    with tempfile.TemporaryDirectory() as directory:
        tmp=Path(directory);out=tmp/'Instinct';out.mkdir()
        fetch(cache,tmp/'deps')
        build('windows',tmp/'card.html')
        book.build(tmp/'book.json')
        env=dict(os.environ,POWERSHELL_TELEMETRY_OPTOUT='1',POWERSHELL_UPDATECHECK='Off',DOTNET_CLI_TELEMETRY_OPTOUT='1')
        subprocess.run([pwsh,'-NoLogo','-NonInteractive','-NoProfile','-File',str(root/'tools/compile.ps1'),str(tmp/'deps'),str(tmp),str(out/'Instinct.exe')],check=True,env=env)
        for rel in ['lib/net462/Microsoft.Web.WebView2.Core.dll','lib/net462/Microsoft.Web.WebView2.WinForms.dll','build/native/x64/WebView2Loader.dll','LICENSE.txt','NOTICE.txt']:
            f=tmp/'deps'/'webview'/rel
            shutil.copyfile(f,out/f.name)
        shutil.copyfile(root/'LICENSE',out/'Instinct-LICENSE.txt')
        exe=(out/'Instinct.exe').read_bytes()
        assert exe[:2]==b'MZ'
        pos=struct.unpack_from('<I',exe,60)[0]
        assert exe[pos:pos+6]==b'PE\x00\x00\x64\x86'
        assert (tmp/'card.html').read_bytes() in exe and (root/'tools/clients.json').read_bytes() in exe
        target.mkdir(exist_ok=True,parents=True)
        archive=tmp/'Instinct-Windows-x64.zip'
        with ZipFile(archive,'w',compression=ZIP_DEFLATED,compresslevel=9) as z:
            for f in sorted(out.iterdir()):z.write(f,'Instinct/'+f.name)
        with ZipFile(archive) as z:assert z.testzip() is None
        shutil.copyfile(archive,target/archive.name)
        print('Windows x64',archive.stat().st_size)
if __name__=='__main__':compile_to(Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3] if len(sys.argv)>3 else 'pwsh')
