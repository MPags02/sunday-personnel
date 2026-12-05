"""Report locations of JSON differences, without publishing either saved career."""

import json
from pathlib import Path
import sys

left, right = [json.loads(Path(name).read_bytes()) for name in sys.argv[1:]]
print("Different career sections:", ", ".join(key for key in sorted(set(left) | set(right)) if left.get(key) != right.get(key)))
for key in sorted(set(left) | set(right)):
    if left.get(key) == right.get(key):
        continue
    differences = []

    def visit(a, b, path):
        if len(differences) >= 8 or a == b:
            return
        if isinstance(a, dict) and isinstance(b, dict):
            for name in sorted(set(a) | set(b)):
                if name not in a or name not in b:
                    differences.append(f"{path}.{name} (missing on one side)")
                else:
                    visit(a[name], b[name], f"{path}.{name}")
                if len(differences) >= 8:
                    break
        elif isinstance(a, list) and isinstance(b, list):
            if len(a) != len(b):
                differences.append(f"{path} (lengths {len(a)} and {len(b)})")
            for index, (first, second) in enumerate(zip(a, b)):
                visit(first, second, f"{path}[{index}]")
                if len(differences) >= 8:
                    break
        else:
            differences.append(path)

    visit(left.get(key), right.get(key), key)
    for path in differences:
        print(path)
