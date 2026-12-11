"""Generate small binary plists with object references that JSON fixtures cannot represent."""

import gzip
import plistlib
import sys

kind, destination = sys.argv[1:]
if kind == "shared":
    array = []
    array.append({"value": sys.stdin.read(), "parent": array})
    # The second key is the only detector keyword. Keep the first occurrence in a different scanner chunk.
    root = {"first": array, "padding": "x" * 32768, "zendesk": array}
elif kind == "gzip":
    root = {"payload": gzip.compress(sys.stdin.buffer.read(), mtime=0)}
elif kind == "budget":
    # Each embedded plist fits on its own. Both references must draw on the outer plist's budget.
    section = {"description": b"sample metadata " * 4096}
    embedded = plistlib.dumps([section] * 160, fmt=plistlib.FMT_BINARY)
    root = {"first": embedded, "second": embedded}
else:
    raise ValueError(kind)

with open(destination, "wb") as target:
    plistlib.dump(root, target, fmt=plistlib.FMT_BINARY, sort_keys=False)
