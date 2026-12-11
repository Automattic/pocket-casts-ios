"""Write decoded plist keys and string values into the scanner's private work directory."""

import json
import plistlib
import sys


def write_strings(value, output, seen):
    if isinstance(value, str):
        print(value, file=output)
    elif isinstance(value, (dict, list)) and id(value) not in seen:
        # A binary plist can reference the same container more than once.
        seen.add(id(value))
        if isinstance(value, dict):
            for key, child in value.items():
                print(key, file=output)
                write_strings(child, output, seen)
        else:
            for child in value:
                write_strings(child, output, seen)


for dump, source in json.load(sys.stdin).items():
    try:
        with open(source, "rb") as plist, open(dump, "w", encoding="utf-8") as output:
            write_strings(plistlib.load(plist), output, set())
    except Exception:
        # Report only the generated filename. Decoder errors can quote input bytes.
        print(dump)
        sys.exit(1)
