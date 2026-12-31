"""Verify the copied desktop plugin using isolated host CLIs, without a model session."""

import json
import os
import select
import time
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


SOURCE = Path(__file__).resolve().parents[1] / "plugin"
MARKET = "instinct-desktop"
PLUGIN_ID = f"instinct@{MARKET}"
SKILLS = {"instinct:companion", "instinct:organize", "instinct:strategy"}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def codex_skills(program, env, cwd):
    """Use the local protocol for metadata only. Never start a model turn."""
    process = subprocess.Popen([program, "app-server", "--stdio"], cwd=cwd, env=env,
                               stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL, bufsize=0)
    def rpc(message):
        process.stdin.write(json.dumps(message).encode() + bytes([10]))
        if "id" not in message:
            return
        until = time.monotonic() + 12
        while time.monotonic() < until:
            if not select.select([process.stdout], [], [], max(0, until - time.monotonic()))[0]:
                break
            response = json.loads(process.stdout.readline())
            if response.get("id") == message["id"]:
                require("result" in response, "Codex metadata request failed")
                return response["result"]
        raise RuntimeError("Codex metadata request timed out")
    try:
        rpc({"id":1, "method":"initialize", "params":{
            "clientInfo":{"name":"instinct","title":"Instinct","version":"0.9.0"}}})
        rpc({"method":"initialized"})
        data = rpc({"id":2, "method":"skills/list", "params":{
            "cwds":[str(cwd)], "forceReload": True}})["data"][0]
        return {s["name"] for s in data["skills"] if s["enabled"]
                and s["name"].startswith("instinct:")}
    finally:
        process.stdin.close()
        process.terminate()
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
        process.stdout.close()


def verify(root,source):
    market_dir = root / "Instinct 本地插件"
    shutil.copytree(source, market_dir)
    plugin = market_dir
    home, codex, claude, work = (root / key for key in ("home", "codex", "claude", "work"))
    for directory in (home, codex, claude, work):
        directory.mkdir()
    (codex / "config.toml").write_text("[analytics]\nenabled = false\n", encoding="utf-8")
    # Resolve the executable paths before dropping inherited keys and host settings.
    programs = {}
    for name in ("claude", "codex"):
        executable = shutil.which(name)
        require(executable, f"{name} is missing from PATH")
        programs[name] = os.path.abspath(executable)
    env = {
        "HOME": str(home), "CODEX_HOME": str(codex), "CLAUDE_CONFIG_DIR": str(claude),
        "TMPDIR": str(root), "PATH": os.defpath, "LANG": "en_US.UTF-8", "CI": "1",
        "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "DISABLE_TELEMETRY": "1",
        "DISABLE_ERROR_REPORTING": "1", "DISABLE_AUTOUPDATER": "1",
        "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1",
    }

    def run(label, program, *args, cwd=work):
        try:
            result = subprocess.run(
                [programs[program], *args], cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                capture_output=True, timeout=45,
            )
        except subprocess.TimeoutExpired:
            raise RuntimeError(f"{label} timed out") from None
        require(result.returncode == 0, f"{label} failed with exit code {result.returncode}")
        try:
            return json.loads(result.stdout)
        except (ValueError, UnicodeError):
            raise RuntimeError(f"{label} did not return JSON") from None

    check = run("Claude validation", "claude", "plugin", "validate", ".", "--strict", "--json", cwd=plugin)
    require(check["success"] is True and check["strict"] is True, "Claude strict validation failed")
    require(set(check["provides"]["skills"]) == SKILLS, "Claude skill mismatch")
    inline = run("Claude list", "claude", "--plugin-dir", plugin, "plugin", "list", "--json")
    require(any(
        entry["id"] == "instinct@inline" and entry["scope"] == "session"
        and entry["enabled"] is True and Path(entry["installPath"]).resolve() == plugin
        for entry in inline
    ), "Claude did not enable the local plugin for this invocation")
    print("PASS  Claude Code: strict validation and temporary plugin enablement")

    market = run("Codex marketplace", "codex", "plugin", "marketplace", "add", ".", "--json",
                 cwd=market_dir)
    require(market["marketplaceName"] == MARKET and Path(market["installedRoot"]).resolve() == market_dir,
            "Codex registered an unexpected marketplace")
    added = run("Codex install", "codex", "plugin", "add", PLUGIN_ID, "--json")
    require(added["pluginId"] == PLUGIN_ID, "Codex installed an unexpected plugin")
    listing = run("Codex list", "codex", "plugin", "list", "-m", MARKET, "--json")
    require(any(
        entry["pluginId"] == PLUGIN_ID and entry["installed"] is True and entry["enabled"] is True
        for entry in listing["installed"]
    ), "Codex did not install and enable the plugin")
    print("PASS  Codex: local marketplace, installation and enablement")

    skills = codex_skills(programs["codex"], env, work)
    require(skills == SKILLS, "Codex skill inventory mismatch")
    print("PASS  Codex skills/list:", ", ".join(sorted(skills)))

    installed = Path(added["installedPath"]).resolve()

    for qualified_name in sorted(SKILLS):
        skill_path = Path("skills") / qualified_name.split(":", 1)[1] / "SKILL.md"
        skill = (installed / skill_path).resolve()
        require(installed.is_relative_to(codex) and skill.is_relative_to(installed) and skill.is_file(),
                f"Missing {qualified_name} inside the isolated Codex installation")
        require(skill.read_bytes() == (plugin / skill_path).read_bytes(),
                f"Installed {qualified_name} differs from the source")
    print("PASS  All installed skills match the distributed files")
    for name in ("companion.cjs","organize.cjs","notes.cjs","book.json"):
        require((installed/"lib"/name).read_bytes()==(plugin/"lib"/name).read_bytes(),"Missing installed helper")
    print("PASS  Installed companion, organization tool and XLSX components match")
    run("Codex remove", "codex", "plugin", "remove", PLUGIN_ID, "--json")
    run("Codex remove marketplace", "codex", "plugin", "marketplace", "remove", MARKET, "--json")
    require(not codex_skills(programs["codex"], env, work), "Skill still loaded after removal")
    require((plugin / "skills/organize/SKILL.md").is_file(), "Plugin source unexpectedly removed")
    print("PASS  Codex uninstall and marketplace removal")

    if os.environ.get("QODER_SCRIPT") or shutil.which("qodercli"):
        q=[shutil.which("node"), os.environ["QODER_SCRIPT"]] if os.environ.get("QODER_SCRIPT") else [shutil.which("qodercli")]
        def qr(*args,read=True):
            r=subprocess.run([*q,"plugin",*args],cwd=work,env=env,stdin=subprocess.DEVNULL,capture_output=True,timeout=40)
            require(not r.returncode, "Qoder plugin operation failed")
            if read:return json.loads(r.stdout)
        report=qr("validate",plugin,"--strict","--json")["report"]
        names={s.split(":")[1] for s in SKILLS}
        require(report["valid"] and not report["diagnostics"] and {i["name"] for i in report["resources"]["skills"]}==names,"Qoder validation")
        qr("install",plugin,read=False)
        registry=qr("list","--json")
        require(len(registry)==1 and registry[0]["enabled"] and registry[0]["id"]=="instinct@local","Qoder installation")
        require({i["name"] for i in registry[0]["resources"]["skills"]}==names, "Qoder skills")
        installed=Path(registry[0]["installPath"]).resolve()
        require(installed.is_relative_to(home) and (installed/"lib/organize.cjs").read_bytes()==(plugin/"lib/organize.cjs").read_bytes(),"Qoder helper mismatch")
        qr("uninstall","instinct",read=False)
        require(qr("list","--json")==[],"Qoder removal")
        print("PASS  Qoder CLI: strict validation, local installation, 3 enabled skills, helper match and removal")
    else: print("SKIP  Qoder CLI unavailable")



if __name__ == "__main__":
    try:
        with tempfile.TemporaryDirectory(prefix="instinct-hosts-") as temporary:
            verify(Path(temporary).resolve(),Path(sys.argv[1]).resolve() if len(sys.argv)>1 else SOURCE)
    except RuntimeError as error:
        sys.exit(f"FAIL  {error}")
    except (KeyError, TypeError, ValueError, AttributeError, OSError) as error:
        sys.exit(f"FAIL  Unexpected CLI response or filesystem error ({type(error).__name__})")
