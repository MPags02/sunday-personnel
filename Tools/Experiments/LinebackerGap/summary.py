"""Summarize the same regular-season fixture seeds in each resolution model."""

import argparse
from collections import Counter
import json
from pathlib import Path


def summarize(rows, seeds):
    selected = [r for r in rows if r["seed"] in seeds]
    assert {r["seed"] for r in selected} == set(seeds)
    totals, losses = Counter(), Counter()
    for report in selected:
        totals.update(report["counts"])
        losses.update(report["lossCredited"])
    backs = {r["seed"]: r["counts"]["top back rushing yards"] for r in selected}
    totals.pop("top back rushing yards")
    return {
        "games": sum(r["games"] for r in selected),
        "points": sum(r["points"] for r in selected),
        "yards_per_back_carry": round(totals["back yards"] / totals["back carries"], 4),
        "ordinary_handoff_loss_finishers": losses,
        "lb_pct_of_named_ordinary_handoff_losses": round(
            100 * losses["LB"] / sum(losses.values()), 2
        ),
        "running_back_yardage_leader_by_seed": backs,
        "counts": totals,
    }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("original", type=Path)
    cli.add_argument("pilot", type=Path)
    cli.add_argument("candidate", type=Path)
    cli.add_argument("seeds", type=int, nargs="+")
    args = cli.parse_args()
    result = {
        name: summarize(
            json.loads(getattr(args, name).read_text(encoding="utf8")), args.seeds
        )
        for name in ("original", "pilot", "candidate")
    }
    print(json.dumps(result, indent=2))
