"""Manage user-level services, keeping source out of the runtime directory."""
from pathlib import Path
import os, plistlib, shutil, subprocess, sys, tempfile

home = Path.home()
root = Path(__file__).resolve().parents[1]
support = home / "Library/Application Support"
base = support / "Mova"
agents = home / "Library/LaunchAgents"
domain = "gui/" + str(os.getuid())
jobs = {
    "power": ("MovaPower", dict(KeepAlive=dict(SuccessfulExit=False),ThrottleInterval=30)),
    "aerialsync": ("MovaAerialSync", dict(StartInterval=300,ThrottleInterval=15,
                   WatchPaths=[str(support/"com.apple.wallpaper/aerials/videos")]))
}

def launch(*args, check=True):
    return subprocess.run(["launchctl", *args], check=check, capture_output=True, text=True)

def service(task):
    archive = None
    for name,(binary,opts) in jobs.items():
        label = "local.mova." + name
        plist = agents / (label+".plist")
        dest = base / "bin" / binary
        job = domain+"/"+label
        result = launch("print",job,check=False)
        if task=="status":
            print(label, *[s.strip() for s in result.stdout.splitlines()
                  if s.startswith(("\tstate =","\tpid =","\tlast exit code ="))] or ["unloaded"])
            continue
        if plist.exists() and plistlib.loads(plist.read_bytes())["ProgramArguments"]!=[str(dest)]:
            raise RuntimeError("Unexpected service path")
        if task=="install":
            shutil.copy2(root/".build"/binary,dest.with_suffix(".new"))
        if result.returncode==0:
            launch("bootout", job)
        if task=="disable":
            if plist.exists():
                if archive is None:
                    (base/"backups").mkdir(parents=True, exist_ok=True)
                    archive = Path(tempfile.mkdtemp(prefix="agents.", dir=base/"backups"))
                plist.rename(archive/plist.name)
            continue
        dest.with_suffix(".new").replace(dest)
        config = dict(Label=label,ProgramArguments=[str(dest)],ProcessType="Background",
                      RunAtLoad=True,**opts)
        tmp = plist.with_suffix(".new")
        tmp.write_bytes(plistlib.dumps(config))
        tmp.replace(plist)
        launch("bootstrap",domain,str(plist))

if __name__=="__main__":
    task = sys.argv[1] if len(sys.argv)==2 else "status"
    if task not in ["install","status","disable"]: sys.exit("install | status | disable")
    if task=="install":
        if not (base/"backend.json").is_file(): sys.exit("Local backend configuration required")
        for d in [base/"bin",base/"sync",agents]: d.mkdir(parents=True,exist_ok=True)
    service(task)
