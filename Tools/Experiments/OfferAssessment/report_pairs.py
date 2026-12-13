import collections
import json
import statistics
import sys
from pathlib import Path

rows = json.loads(Path(sys.argv[1]).read_text())
actions = collections.defaultdict(list)
for row in rows:
    actions[row["action"]].append((row["originalNS"], row["preparedNS"]))

rounds = [pairs for action, pairs in actions.items() if action.startswith("Bidding round ")]
actions["All bidding rounds"] = [(sum(old), sum(new)) for old, new in
                                 (zip(*pairs, strict=True) for pairs in zip(*rounds, strict=True))]
print("| Action | Original median | Prepared median | Median pair change | Prepared faster |")
print("| --- | ---: | ---: | ---: | ---: |")
for action, pairs in actions.items():
    before, after = zip(*pairs, strict=True)
    delta = statistics.median(b - a for a, b in pairs) / 1e6
    wins = sum(b < a for a, b in pairs)
    print(f"| {action} | {statistics.median(before)/1e6:,.2f} ms | {statistics.median(after)/1e6:,.2f} ms |"
          f" {delta:+.2f} ms | {wins}/{len(pairs)} |")
