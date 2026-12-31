"""Validate WorkBuddy skill and run an offline local marketplace cycle with a fresh home."""
from pathlib import Path
import os,sys,json,shutil,subprocess,tempfile,time,zipfile
def run(plugin,skill,program):
    node=shutil.which("node")
    if not node or not program.is_file():raise RuntimeError("A local CodeBuddy CLI entry is required")
    with tempfile.TemporaryDirectory(prefix="instinct-buddy-") as directory:
        base=Path(directory).resolve()
        for name in ['home','work','tmp','store','instinct']:(base/name).mkdir()
        root=base/'store'/'instinct'
        shutil.copytree(plugin,root)
        with zipfile.ZipFile(skill) as z:
            assert set(z.namelist())=={'SKILL.md','LICENSE.txt','scripts/companion.cjs','scripts/win-release.json'}
            assert z.read('LICENSE.txt')==(Path(__file__).resolve().parents[1]/'LICENSE').read_bytes()
            z.extractall(base/'instinct')
        for path in ['companion.cjs','win-release.json']:
            assert (base/'instinct/scripts'/path).read_bytes()==(root/'lib'/path).read_bytes()
        assert (base/'instinct/SKILL.md').read_text().startswith('---\nname: instinct\ndescription: ')
        meta=base/'store'/'.codebuddy-plugin'/'marketplace.json'
        meta.parent.mkdir()
        meta.write_text(json.dumps({'name':'instinct-desktop','owner':{'name':'Bravo Lei'},'plugins':[{'name':'instinct','description':'Instinct companion','source':'./instinct','version':'0.9.0'}]}))
        env={'HOME':str(base/'home'),'TMPDIR':str(base/'tmp'),'PATH':str(Path(node).parent)+':/usr/bin:/bin','CI':'1','NO_COLOR':'1','CODEBUDDY_DISABLE_AUTO_MEMORY':'1','DISABLE_TELEMETRY':'1','DISABLE_AUTOUPDATER':'1'}
        def execute(args):
            r=subprocess.run([node,*args],stdin=subprocess.DEVNULL,cwd=base/'work',env=env,capture_output=True,timeout=40)
            assert r.returncode==0
            return (r.stdout+r.stderr).decode(errors='replace')
        status=json.loads(execute([base/'instinct/scripts/companion.cjs','status']))
        assert 'workbuddy' in status['cliCandidates'] and not status['loginChecked']
        print('PASS  ZIP contains importable skill entry and matching helper. Local-only status returned without checking login.')
        def command(*args):
            for attempt in range(3):
                report=execute([program,'plugin',*args])
                if 'Lock file is already being held' not in report:break
                time.sleep(1)
            assert '✘' not in report and 'Failed to' not in report
            return report
        for name in ['.codebuddy-plugin','.workbuddy-plugin']:
            msg=command('validate',root/name/'plugin.json')
            assert 'Validation passed' in msg and '"valid": true' in msg
        print('PASS  Both Tencent plugin manifests validated with '+program.name)
        assert 'added successfully' in command('marketplace','add',base/'store')
        assert 'Successfully installed' in command('install','instinct@instinct-desktop')
        items=json.loads(command('list','--json'))
        assert len(items)==1 and items[0]['id']=='instinct@instinct-desktop' and items[0]['enabled'] and items[0]['version']=='0.9.0'
        installed=Path(items[0]['installPath']).resolve()
        assert installed.is_relative_to(base/'home')
        for name in ['skills/companion/SKILL.md','skills/strategy/SKILL.md','skills/organize/SKILL.md','lib/companion.cjs','lib/win-release.json']:
            assert (installed/name).read_bytes()==(root/name).read_bytes()
        print('PASS  Temporary local marketplace installed enabled plugin, verified 3 skills and launcher files')
        assert 'Successfully uninstalled' in command('uninstall','instinct@instinct-desktop')
        assert json.loads(command('list','--json'))==[]
        assert 'removed successfully' in command('marketplace','remove','instinct-desktop')
        print('PASS  Removed from isolated home, empty list confirmed, temporary marketplace removed')
if __name__=='__main__':run(*[Path(arg).resolve() for arg in sys.argv[1:]])
