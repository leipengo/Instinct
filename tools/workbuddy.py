"""Create the importable WorkBuddy skill from an explicit file list."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import json,sys,tempfile,os
root=Path(__file__).resolve().parents[1]
def build(plugin,output):
    source=root/'workbuddy'/'instinct'/'SKILL.md'
    if not source.is_file() or source.is_symlink():raise ValueError('Missing skill')
    members={'SKILL.md':source.read_bytes(), 'LICENSE.txt':(root/'LICENSE').read_bytes()}
    with ZipFile(plugin) as z:
        for name in ['companion.cjs','win-release.json']:
            body=z.read('Instinct-Plugin/lib/'+name)
            if body!=(root/'plugin'/'lib'/name).read_bytes():raise ValueError('Rebuild plugin with --sync first')
            members['scripts/'+name]=body
    assert len(json.loads(members['scripts/win-release.json']))==4
    output.parent.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as folder:
        temp=Path(folder)/'skill.zip'
        with ZipFile(temp,'w',compression=ZIP_DEFLATED,compresslevel=9) as z:
            for key,value in sorted(members.items()):
                z.writestr(key,value)
        with ZipFile(temp) as z:
            assert not z.testzip() and set(z.namelist())==set(members)
            assert all(z.read(k)==v for k,v in members.items())
        os.replace(temp,output)
    print('PASS  WorkBuddy skill archive, root SKILL.md, license and 2 matching helpers')
if __name__=='__main__':build(Path(sys.argv[1]),Path(sys.argv[2]))
