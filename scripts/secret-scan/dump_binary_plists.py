"""Decode binary plists in order. Manifest strings are text, integers refer to separate data files."""

import json
import plistlib
import sys
from pathlib import Path


def plist_values(value, seen):
    if isinstance(value, str):
        yield value
    elif isinstance(value, bytes):
        if value.startswith(b"bplist00"):
            yield from plist_values(plistlib.loads(value), set())
        else:
            yield value
    elif isinstance(value, (dict, list)) and id(value) not in seen:
        # Containers can have cyclic references.
        seen.add(id(value))
        if isinstance(value, dict):
            for key, child in value.items():
                yield key
                yield from plist_values(child, seen)
        else:
            for child in value:
                yield from plist_values(child, seen)


def dump_plist(source, directory):
    directory.mkdir()
    data_ids = {}
    with open(source, "rb") as plist, (directory / "values.jsonl").open("w", encoding="utf-8") as manifest:
        for index, value in enumerate(plist_values(plistlib.load(plist), set())):
            if isinstance(value, bytes):
                # Keep every reference in key order while storing shared data only once.
                if value not in data_ids:
                    data_ids[value] = index
                    (directory / f"{index}.bin").write_bytes(value)
                value = data_ids[value]
            print(json.dumps(value), file=manifest)


for dump, source in json.load(sys.stdin).items():
    try:
        dump_plist(source, Path(dump))
    except Exception:
        # Report only the generated filename. Decoder errors can quote input bytes.
        print(dump)
        sys.exit(1)
