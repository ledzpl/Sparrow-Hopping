"""Construct a relocatable, allowlisted, offline application payload on Apple Silicon."""
from __future__ import annotations

import argparse
import platform
import shutil
import sys
from importlib import metadata
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from index_weights import build
from engine.assets import INDEX, PINNED, validate

ROOT = Path(__file__).resolve().parents[1]
PYTHON = "python3.13"


def copy_tree(src: Path, dst: Path, *extra):
    # Don't carry installer caches, extended attributes, scripts or user settings.
    ignore = shutil.ignore_patterns(".DS_Store", "__pycache__", "*.pyc", ".cache",
                                   "tests", "test", "benchmarks", *extra)
    shutil.copytree(src, dst, ignore=ignore, copy_function=shutil.copy)


def package_python(destination: Path):
    if sys.version_info[:2] != (3, 13) or sys.platform != "darwin" or platform.machine() != "arm64":
        raise SystemExit("Build with CPython 3.13 for Apple Silicon.")
    base = Path(sys.base_prefix)
    (destination / "bin").mkdir(parents=True)
    shutil.copy(base / "bin" / PYTHON, destination / "bin" / PYTHON)
    stdlib = destination / "lib" / PYTHON
    copy_tree(base / "lib" / PYTHON, stdlib, "site-packages", "_tkinter*", "tkinter",
              "idlelib", "ensurepip", "turtledemo", "venv", "config-3.13-darwin")
    # uv fills in the absolute installation prefix in this generated table.
    # Resolve it inside the relocated app without shipping the builder's path.
    config = stdlib / "_sysconfigdata__darwin_darwin.py"
    data = config.read_text().replace(str(base), "@HANJARI_PREFIX@")
    config.write_text(data + """
import sys
build_time_vars = {
    key: value.replace("@HANJARI_PREFIX@", sys.base_prefix) if isinstance(value, str) else value
    for key, value in build_time_vars.items()
}
""")
    site = stdlib / "site-packages"
    site.mkdir()
    for line in (ROOT / "engine/requirements.txt").read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        name, version = line.split("==")
        distribution = metadata.distribution(name)
        if distribution.version != version:
            raise SystemExit(f"Expected {name} {version}, got {distribution.version}")
        package = name.replace("-", "_")
        for item in (package, f"{package}-{version}.dist-info"):
            copy_tree(distribution.locate_file(item), site / item)
    print(f"Bundled CPython {platform.python_version()} and four local packages")


def package_models(source: Path, destination: Path):
    for name in PINNED:
        if name == INDEX:
            continue
        target = destination / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(source / name, target)
    build(destination, destination / INDEX)
    validate(destination, full=True)
    print("Verified eight original model files and the tensor index")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("models", type=Path)
    parser.add_argument("resources", type=Path)
    args = parser.parse_args()
    resources = args.resources
    resources.mkdir(parents=True, exist_ok=True)
    copy_tree(ROOT / "licenses", resources / "licenses")
    engine = resources / "engine"
    engine.mkdir()
    for name in ("__init__", "alignment", "assets", "community", "main", "models", "networks",
                 "pyannote_vbx", "worker"):
        shutil.copy(ROOT / "engine" / (name + ".py"), engine)
    package_python(resources / "python")
    package_models(args.models, resources / "models")
    for file in resources.rglob("*"):
        if file.is_symlink():
            raise SystemExit(f"Unexpected link in app: {file.relative_to(resources)}")


if __name__ == "__main__":
    main()
