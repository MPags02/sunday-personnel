import sys
from pathlib import Path

path = Path(sys.argv[1])
lines = path.read_text().splitlines(keepends=True)
for initial in ("retirees = (retirees ?? []) + [", "if retirees == nil { retirees = [] }"):
    matches = [i for i, line in enumerate(lines) if line.lstrip().startswith(initial)]
    if not matches:
        continue
    if len(matches) != 2:
        raise ValueError("Expected the two retirement append sites")
    width = 1 if initial.startswith("retirees") else 2
    for index in reversed(matches):
        original = lines[index:index + width]
        indent = original[0][:len(original[0]) - len(original[0].lstrip())]
        lines[index:index + width] = [indent + "RetirementAppendTrace.measure {\n", *["    " + line for line in original], indent + "}\n"]
    break
else:
    raise ValueError("No recognized retirement append sites")
path.write_text("".join(lines))
