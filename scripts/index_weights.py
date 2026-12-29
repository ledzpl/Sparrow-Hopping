"""Build-time only: describe tensor locations in the two pinned HF checkpoints.

The app reads tensors using this JSON index and never executes pickle. Refuse
unrecognized file hashes before interpreting the restricted tensor metadata.
"""
from __future__ import annotations

import argparse
import sys
import io
import json
import pickle
import zipfile
from collections import OrderedDict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from engine.assets import PINNED, check


class Metadata:
    def __init__(self, value=None):
        self.value = value


def tensor(storage, offset, sizes, strides, *_):
    dtype, key = storage
    return {"dtype": dtype, "key": key, "offset": offset, "shape": list(sizes), "strides": list(strides)}


class Layout(pickle.Unpickler):
    def find_class(self, module, name):
        if (module, name) == ("collections", "OrderedDict"):
            return OrderedDict
        if module == "torch._utils" and name == "_rebuild_tensor_v2":
            return tensor
        if module == "torch" and name in ("FloatStorage", "LongStorage"):
            return {"FloatStorage": "<f4", "LongStorage": "<i8"}[name]
        if module == "pyannote.audio.core.task" and name in ("Specifications", "Problem", "Resolution"):
            return Metadata
        raise ValueError(f"Unsupported checkpoint metadata: {module}.{name}")

    def persistent_load(self, pid):
        kind, dtype, key, _, _ = pid
        if kind != "storage" or dtype not in ("<f4", "<i8") or not key.isdecimal():
            raise ValueError("Unsupported tensor storage")
        return dtype, key


def build(root: Path, output: Path):
    manifest = {}
    for part in ("segmentation", "embedding"):
        rel = f"community-1/{part}/pytorch_model.bin"
        path = root / rel
        check(path, PINNED[rel])
        with zipfile.ZipFile(path) as z:
            storage = next(n for n in z.namelist() if n.endswith("/data.pkl"))
            prefix = storage[:-8]
            data = Layout(io.BytesIO(z.read(storage))).load()
            tensors = {k: v for k, v in data["state_dict"].items() if v["dtype"] == "<f4"}
            for meta in tensors.values():
                meta["key"] = prefix + "data/" + meta["key"]
                z.getinfo(meta["key"])
            manifest[part] = tensors
            print(f"Indexed {part} ({len(tensors)} float tensors)")
    output.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("models", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    build(args.models, args.output)
