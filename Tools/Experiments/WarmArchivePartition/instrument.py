import sys
from pathlib import Path

path = Path(sys.argv[1])
code = path.read_text()
for call in ("SeasonVault.split(&live, like: cached?.vault)", "SeasonVault.split(&live)"):
    if code.count(call) != 1:
        raise ValueError(f"Missing unique call: {call}")
    code = code.replace(call, f"SplitTrace.measure {{ {call} }}")
path.write_text(code)
