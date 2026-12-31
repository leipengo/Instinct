"""Assemble a self-contained local plugin and bind the Windows launcher to this build."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from hashlib import sha256
import argparse
import json
import os
import tempfile

root = Path(__file__).resolve().parents[1] / "plugin"
members = (
    "README.md", "plugin.json", ".agents/plugins/marketplace.json",
    ".claude-plugin/plugin.json", ".qoder-plugin/plugin.json",
    ".workbuddy-plugin/plugin.json", ".codebuddy-plugin/plugin.json",
    "skills/companion/SKILL.md", "skills/strategy/SKILL.md", "skills/organize/SKILL.md",
    "lib/companion.cjs", "lib/notes.cjs", "lib/organize.cjs", "lib/book.json",
)
binaries = ("Instinct.exe", "Microsoft.Web.WebView2.Core.dll",
            "Microsoft.Web.WebView2.WinForms.dll", "WebView2Loader.dll")

def build(windows, target, sync=False):
    with ZipFile(windows) as src:
        expected={"Instinct/"+name for name in (*binaries,"LICENSE.txt","NOTICE.txt","Instinct-LICENSE.txt")}
        if set(src.namelist())!=expected or len(src.namelist())!=len(expected) or src.testzip():
            raise ValueError("Incomplete Windows build")
        digests={name: sha256(src.read("Instinct/"+name)).hexdigest() for name in binaries}
    sums = (json.dumps(digests,indent=2,sort_keys=True)+"\n").encode()
    payload={"lib/win-release.json":sums, "LICENSE":(root.parent/"LICENSE").read_bytes()}
    for name in members:
        f = root/name
        if not f.is_file() or f.is_symlink() or f.resolve()!=f:
            raise ValueError(name)
        payload[name]=f.read_bytes()
    target.parent.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as d:
        packed=Path(d)/"plugin.zip"
        with ZipFile(packed,"w",compression=ZIP_DEFLATED,compresslevel=9) as out:
            for name,data in sorted(payload.items()):
                out.writestr("Instinct-Plugin/"+name,data)
        with ZipFile(packed) as check:
            assert check.testzip() is None
            for name,data in payload.items():
                assert check.read("Instinct-Plugin/"+name)==data
        os.replace(packed,target)
    if sync:
        (root/"lib"/"win-release.json").write_bytes(sums)
    print("Plugin verified",len(payload),"files and",len(binaries),"Windows digests")

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("windows",type=Path)
    parser.add_argument("target",type=Path)
    parser.add_argument("--sync",action="store_true",help="Refresh the companion checksum file in the source tree too")
    args=parser.parse_args()
    build(args.windows,args.target,args.sync)
