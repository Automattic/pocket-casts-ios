"""Decode binary plists in order. Manifest strings are text, integers refer to separate data files."""

import json
import plistlib
import sys
from pathlib import Path


class ExpansionLimit(Exception):
    """The plist's expanded representation would exceed the per-file work budget."""


def plist_values(root, budget):
    active = set()

    def visit(value):
        nonlocal budget
        # Count every visit, including empty containers, and the length of text/data processed.
        budget -= 1 + (len(value) if isinstance(value, (str, bytes)) else 0)
        if budget < 0:
            raise ExpansionLimit

        if isinstance(value, str):
            yield value
        elif isinstance(value, bytes):
            if value.startswith(b"bplist00"):
                yield from visit(plistlib.loads(value))
            else:
                yield value
        elif isinstance(value, (dict, list)) and id(value) not in active:
            # Stop only a back-reference on the current path. A later key needs its own context.
            active.add(id(value))
            if isinstance(value, dict):
                for key, child in value.items():
                    yield from visit(key)
                    yield from visit(child)
            else:
                for child in value:
                    yield from visit(child)
            active.remove(id(value))

    return visit(root)


def dump_plist(source, directory):
    directory.mkdir()
    data_ids = {}
    with open(source, "rb") as plist, (directory / "values.jsonl").open("w", encoding="utf-8") as manifest:
        # Allow ordinary sharing in small plists, then scale the work limit with the serialized input.
        budget = max(16 * 1024 * 1024, 32 * Path(source).stat().st_size)
        for index, value in enumerate(plist_values(plistlib.load(plist), budget)):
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
    except ExpansionLimit:
        print(dump)
        sys.exit(3)
    except Exception:
        # Report only the generated filename. Decoder errors can quote input bytes.
        print(dump)
        sys.exit(1)
