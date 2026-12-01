"""Longitudinal and lateral motion in the 0.2 seconds approaching the first hit."""

import argparse
import json
from pathlib import Path
from statistics import median

from tracking import FRAMES, open_tracking

MOTION = """
select c.gameId,c.playId,c.ballCarrierDisplayName,c.name,c.playResult,c.playDescription,
    c.sign*(c.carrierX-c.scrimmage) as depth,
    c.sign*(r.x-r0.x)*5 as backForward,c.sign*(t.x-t0.x)*5 as defenderForward,
    (r.y-r0.y)*5 as backAcross,(t.y-t0.y)*5 as defenderAcross
from collisions c
join tracking t on c.gameId=t.gameId and c.playId=t.playId and c.hit=t.frameId and c.tackler=t.nflId
join tracking t0 on c.gameId=t0.gameId and c.playId=t0.playId and c.hit-2=t0.frameId and c.tackler=t0.nflId
join tracking r on c.gameId=r.gameId and c.playId=r.playId and c.hit=r.frameId and c.ballCarrierId=r.nflId
join tracking r0 on c.gameId=r0.gameId and c.playId=r0.playId and c.hit-2=r0.frameId and c.ballCarrierId=r0.nflId
where c.position in ('MLB','ILB') and c.yardsToGo>2 and c.sign*(c.carrierX-c.scrimmage)<-0.5
order by c.gameId,c.playId
"""


def summarize(rows):
    return {
        "plays": len(rows),
        "median_back_forward_yd_s": round(median(r["backForward"] for r in rows), 2),
        "median_defender_forward_yd_s": round(
            median(r["defenderForward"] for r in rows), 2
        ),
        "median_back_lateral_yd_s": round(
            median(abs(r["backAcross"]) for r in rows), 2
        ),
        "median_defender_lateral_yd_s": round(
            median(abs(r["defenderAcross"]) for r in rows), 2
        ),
        "median_gain_after_first_contact_yd": round(
            median(r["playResult"] - r["depth"] for r in rows), 2
        ),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("data", type=Path)
    db = open_tracking(parser.parse_args().data)
    db.execute(FRAMES)
    result = db.execute(MOTION)
    columns = [field[0] for field in result.description]
    rows = [dict(zip(columns, row)) for row in result.fetchall()]
    output = {}
    for mark in (-3, -2, -1):
        on_mark = [r for r in rows if mark - 0.5 < r["depth"] <= mark + 0.5]
        for key, group in (
            ("loss", [r for r in on_mark if r["playResult"] < 0]),
            ("recovered", [r for r in on_mark if r["playResult"] >= 0]),
        ):
            if group:
                output[f"{mark} / {key}"] = summarize(group)
    cases = [
        next(r for r in rows if r["gameId"] == 2022091103 and r["playId"] == 1947),
        next(
            r
            for r in rows
            if -2.5 < r["depth"] <= -1.5
            and r["playResult"] >= 2
            and r["backForward"] > 3
        ),
    ]
    output["gamebook_examples"] = [
        {
            key: round(value, 2) if isinstance(value, float) else value
            for key, value in r.items()
        }
        for r in cases
    ]
    print(json.dumps(output, indent=2))


if __name__ == "__main__":
    main()
