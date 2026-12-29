"""Use standard UTF-8 entry names and POSIX modes in the self-contained Mac ZIP."""
from pathlib import Path
import sys
import unicodedata
import zipfile

app = Path(sys.argv[1])
target = Path(sys.argv[2])
name = unicodedata.normalize("NFC", app.name)
with zipfile.ZipFile(target, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=3) as z:
    for path in [app, *sorted(app.rglob("*"))]:
        relative = path.relative_to(app)
        if path.is_symlink() or "__pycache__" in relative.parts or path.name == ".DS_Store":
            raise ValueError(f"Unexpected file in signed app {relative}")
        z.write(path, Path(name) / relative)
with zipfile.ZipFile(target) as z:
    if any(not item.filename.startswith(name + "/") for item in z.infolist()):
        raise ValueError("Invalid ZIP root or encoding")
    for binary in ["MacOS/Sparrow Hopping", "Resources/python/bin/python3.13"]:
        entry = z.getinfo(name + "/Contents/" + binary)
        if not (entry.external_attr >> 16) & 0o111:
            raise ValueError(f"Missing executable bit on {binary}")
    error = z.testzip()
    if error:
        raise ValueError(f"CRC failed on {error}")
    print(f"Verified {len(z.infolist())} entries in {target.name}")
