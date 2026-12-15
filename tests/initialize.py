from pathlib import Path
import json
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from initialize import initialize, NATIVE

with tempfile.TemporaryDirectory() as temp:
    home = Path(temp)
    base = home / "Library/Application Support/Mova"
    initialize(home)
    manifest = base / "Library/library.json"
    assert json.loads(manifest.read_text()) == {"wallpapers": []}
    assert (home / "Library/Containers" / NATIVE["identifier"] / "Data/Documents").is_dir()
    assert (base / "Library/Masters").is_dir() and (base / "Library/Thumbnails").is_dir()
    data = b'{"wallpapers":[{"title":"keep"}]}'
    manifest.write_bytes(data)
    initialize(home)
    assert manifest.read_bytes() == data
    config = base / "backend.json"
    config.write_text("{}")
    try:
        initialize(home)
    except ValueError:
        assert config.read_text() == "{}"
    else:
        raise AssertionError("Unexpected backend overwritten")
    print("PASS empty library, repeat install, incompatible backend")

with tempfile.TemporaryDirectory() as temp:
    home = Path(temp)
    base = home / "Library/Application Support/Mova"
    base.mkdir(parents=True)
    config = base / "backend.json"
    old = dict(NATIVE, app="/Applications/Mova.app", custom="keep")
    config.write_text(json.dumps(old))
    docs = home / "Library/Containers" / NATIVE["identifier"] / "Data/Documents"
    (docs / "Picker").mkdir(parents=True)
    (docs / "extension.log").write_text("previous")
    (docs / "selection.json").write_text("untouched")
    initialize(home)
    initialize(home)
    assert json.loads(config.read_text()) == dict(old, app=str(home / "Applications/Mova.app"))
    assert json.loads(next((base / "backups").glob("config.*/backend.json")).read_text()) == old
    log = home / "Library/Logs/Mova/extension.log"
    assert log.read_text() == "previous" and log.samefile(docs.parent / "Library/Logs/Mova/extension.log")
    assert (docs.parent / "Library/Caches/Mova/Picker").is_dir()
    assert (docs / "selection.json").read_text() == "untouched"
    print("PASS path migration, backup, sandbox log and cache")
