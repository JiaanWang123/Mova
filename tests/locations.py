"""Exercise bundle placement and rollback without touching LaunchServices."""
import json
from pathlib import Path
import os
from subprocess import CompletedProcess
import sys
import tempfile
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import bundles

with tempfile.TemporaryDirectory() as tmp:
    home = Path(tmp).resolve()
    apps = home / "Applications"
    shared = home / "shared"
    base = home / "Library/Application Support/Mova"
    for folder in (apps, shared, base):
        folder.mkdir(parents=True)
    config = base / "backend.json"
    original = dict(bundles.NATIVE, app="/Applications/Mova.app")
    config.write_text(json.dumps(original))
    for name in bundles.identifiers:
        (shared / (name + ".app")).mkdir()
    shortcut = apps / "Mova.app"
    shortcut.symlink_to(shared / shortcut.name)
    existing = bundles.existing

    def simulate(*command, **opts):
        if command[0] == "ditto":
            command[2].mkdir()
            (command[2] / "new").touch()

    with patch.multiple(bundles, home=home, apps=apps, base=base,
                        existing=lambda name: existing(name, shared),
                        run=simulate, verify=lambda *_: None, selected=lambda: False), \
         patch.object(bundles.subprocess, "run", return_value=CompletedProcess([],1)), \
         patch.object(bundles.os, "getuid", return_value=shared.stat().st_uid or 501), \
         patch.object(sys, "argv", ["bundles.py"]), patch.object(bundles, "activate") as activate:
        def fail_new_provider(bundle):
            if bundle == apps / "MovaProvider.app":
                raise RuntimeError("Simulated registration failure")
        activate.side_effect = fail_new_provider
        try:
            bundles.main()
        except RuntimeError as error:
            assert str(error) == "Simulated registration failure"
        else:
            raise AssertionError("Failed registration accepted")
        assert shortcut.is_symlink() and shortcut.is_dir()
        assert json.loads(config.read_text()) == original
        assert (shared / "MovaProvider.app").is_dir()
        activate.side_effect = None
        bundles.main()
        bundles.main()
        assert not shortcut.is_symlink() and (shortcut / "new").exists()
        assert not list(shared.iterdir())
        sys.argv.append("--uninstall")
        bundles.main()
        assert not list(apps.iterdir())
        assert config.is_file() and (base / "Library/library.json").is_file()
        print("PASS simulated rollback, shortcut migration, update and uninstall")
