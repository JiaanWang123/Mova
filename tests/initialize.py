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
