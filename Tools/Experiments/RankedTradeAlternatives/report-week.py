from pathlib import Path
from random import Random
from statistics import mean, median, quantiles
import json
import sys


rows = json.loads(Path(sys.argv[1]).read_text())
assert [r["block"] for r in rows] == list(range(1, 25))
assert [r["eagerOutside"] for r in rows] == [i % 2 == 0 for i in range(24)]
assert len({(r["decisions"], r["eagerQuotes"], r["rankedQuotes"]) for r in rows}) == 1


def comparison(label, before, after):
    eager = [r[before] for r in rows]
    ranked = [r[after] for r in rows]
    assert all(len(timing) == 2 for timing in eager + ranked)
    savings = [(mean(a) - mean(b)) / 1_000_000 for a, b in zip(eager, ranked)]
    rng = Random(445)
    low, *_, high = quantiles([median(rng.choices(savings, k=len(savings))) for _ in range(10_000)], n=40)
    eager_repeat = median(abs(a-b) / 1_000_000 for a, b in eager)
    ranked_repeat = median(abs(a-b) / 1_000_000 for a, b in ranked)
    speedups = sum(value > 0 for value in savings)
    print(f"| {label} | {median(savings):.3f} [{low:.3f}, {high:.3f}] | "
          f"{median(savings[::2]):.3f} | {median(savings[1::2]):.3f} | "
          f"{eager_repeat:.3f} / {ranked_repeat:.3f} | {speedups}/24 |")


print("## Season 30 Week 8 repeat\n")
print(f"All 96 actions matched the same stored career and threshold sequence. "
      f"Eager and ranked quotes were {rows[0]['eagerQuotes']} and {rows[0]['rankedQuotes']} per action.\n")
print("| Scope | Paired median ms saved [95% interval] | Eager outside ms saved | "
      "Ranked outside ms saved | Median same-version difference, ms | Ranked faster |")
print("| --- | ---: | ---: | ---: | ---: | ---: |")
comparison("Trade alternative search", "eagerThresholdNS", "rankedThresholdNS")
comparison("Entire advance", "eagerActionNS", "rankedActionNS")
