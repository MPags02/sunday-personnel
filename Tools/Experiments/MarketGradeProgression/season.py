"""Follow a veteran's current overall through development and reopen his previously filed spring offer."""

import argparse
import json
from math import floor
from pathlib import Path
import runpy
import shutil
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def grade(p):
    groups = [
        (("QB",), {"technique": 0.42, "awareness": 0.33, "power": 0.25}),
        (("RB", "WR", "TE"), {"speed": 0.3, "hands": 0.3, "technique": 0.25, "awareness": 0.15}),
        (("OT", "OG", "C", "DT"), {"power": 0.4, "technique": 0.4, "awareness": 0.2}),
        (("CB", "S"), {"speed": 0.35, "technique": 0.35, "awareness": 0.3}),
        (("LB", "EDGE"), {"power": 0.28, "speed": 0.26, "technique": 0.27, "awareness": 0.19}),
        (("K", "P"), {"power": 0.45, "technique": 0.55}),
    ]
    weights = next(w for positions, w in groups if p["position"] in positions)
    return floor(sum(p["skills"][k] * v for k, v in weights.items()) + 0.5)


def people(state):
    players = {p["id"]: p for team in state["clubs"] for p in team["players"]}
    for groups in ("practice", "injured"):
        for roster in state["market"].get("reserves", {}).get(groups, {}).values():
            players.update((p["id"], p) for p in roster)
    players.update((p["id"], p) for p in state["market"]["freeAgents"])
    return players


def run(args):
    args.directory.mkdir()
    origin = args.directory / "league"
    origin.mkdir()
    with engine(args.engine, origin) as send:
        initial = send("new", seed=args.seed)
        key = initial["careerID"]
        send("job", key=initial["rows"][args.job]["key"])
        file = origin / (key + ".career")

        def state():
            return read_career(file, include_history=False)

        def keep(name):
            d = args.directory / name
            d.mkdir()
            shutil.copyfile(file, d / file.name)

        def rows(view):
            return {int(r["key"]): r for r in send("view", screen=view)["rows"]}

        def spring():
            send("seasonEnd")
            saved = state()
            prior = people(saved)
            send("load", key=key)
            who = saved["userClub"]
            review = {
                pid: int(row["card"]["grade"])
                for pid, row in rows("Roster").items()
                if row["card"]["grade"].isdigit()
            }
            room = send("retention")
            if not room.get("phase"):
                send("job", key=room["rows"][0]["key"])
            send("freeAgency")
            live = state()
            actual = people(live)
            user = live["userClub"]
            filed_clubs = live["market"]["lastRosterSeason"]
            expected = set(filed_clubs["playersByClub"][str(user)]) | set(
                filed_clubs.get("practiceByClub", {}).get(str(user), [])
            )
            report = rows("Free agents")
            comparisons = []
            for pid, r in report.items():
                rating = r["card"]["grade"]
                if pid in expected:
                    assert rating == str(grade(actual[pid])), (
                        actual[pid]["name"],
                        rating,
                        grade(actual[pid]),
                    )
                    comparisons.append(
                        {
                            "id": pid,
                            "name": actual[pid]["name"],
                            "position": actual[pid]["position"],
                            "review": grade(prior[pid]),
                            "live": int(rating),
                            "seenAtReview": review.get(pid) if user == who else None,
                        }
                    )
                else:
                    assert not rating.isdigit(), (pid, rating)
            return user, report, comparisons

        club, live, first = spring()
        keep("first-spring")
        selected = None
        # Prefer a returning player whose overall changed through the offseason and can fit the budget.
        for row in sorted(first, key=lambda r: (r["review"] == r["live"], abs(r["live"] - 59), r["id"])):
            pid = row["id"]
            action = next(a for a in live[pid]["actions"] if a["code"] == "offer")
            annual = max(2000, int(action["annual"] * 1.4 / 50) * 50)
            terms = dict(key=str(pid), annual=annual, years=1, guaranteed=annual, option="Even")
            preview = send("previewTerms", **terms)
            if preview["offerCheck"]["canSubmit"]:
                send("offer", screen="Free agents", **terms)
                selected = row
                break
        assert selected
        pending = rows("Pending offers")[pid]["card"]
        assert pending["grade"] == str(selected["live"])
        send("resolve")
        send("load", key=key)
        filed_page = send("view", screen="Bidding results")
        filed = next(r for r in filed_page["rows"] if int(r["key"]) == pid)
        assert filed["card"]["grade"] == pending["grade"]
        keep("filed-bid")
        # Begin the draft directly after this settled round, retaining the actual last bid throughout the year.
        draft = send("draft")
        while draft["phase"] == "Draft":
            draft = send("pick", screen="Scouting", key=draft["rows"][0]["key"])
        send("finishPreseason")
        send("camp")
        send("next")
        send("load", key=key)
        opening = state()
        assert opening["market"]["lastBiddingRound"]["year"] == 2027
        old_entries = {e["player"]["id"]: e for e in opening["market"]["lastBiddingRound"]["entries"]}
        club2, later, second = spring()
        keep("second-spring")
        filed_again = send("view", screen="Bidding results")
        now = state()
        current_people = people(now)
        player = current_people.get(pid)
        current_owner = next(
            (t["id"] for t in now["clubs"] if any(p["id"] == pid for p in t["players"])), None
        )
        last_clubs = [
            int(c)
            for c, members in now["market"]["lastRosterSeason"]["playersByClub"].items()
            if pid in members
        ]
        snapshots = []
        for r in filed_again["rows"]:
            member = int(r["key"])
            base = old_entries[member]
            original = base.get("filedRange")
            present = current_people.get(member)
            if original is not None and base.get("rangeObserver") == club2:
                assert r["card"]["grade"] == original
            if present is not None and (
                member == pid or r["card"]["grade"].isdigit() and int(r["card"]["grade"]) != grade(present)
            ):
                snapshots.append(
                    dict(
                        id=member,
                        name=present["name"],
                        filed=r["card"]["grade"],
                        savedGrade=grade(base["player"]),
                        live=grade(present),
                        observer=base.get("rangeObserver"),
                    )
                )
        after = next((r for r in filed_again["rows"] if int(r["key"]) == pid), None)
        live_card = later.get(pid) or (rows("Roster").get(pid) if current_owner == club2 else None)
        result = dict(
            seed=args.seed,
            firstObserver=club,
            secondObserver=club2,
            firstFreeAgents=len(live),
            secondFreeAgents=len(later),
            first=first,
            second=second,
            bid=dict(
                **selected,
                offered=terms,
                firstTitle=filed_page["title"],
                firstCard=filed["card"]["grade"],
                outcome=filed["cells"][2],
                laterTitle=filed_again["title"],
                oldCard=after["card"]["grade"] if after else None,
                liveCard=(live_card or {}).get("card", {}).get("grade"),
                liveOverall=grade(player) if player else None,
                priorClubs=last_clubs,
                currentOwner=current_owner,
            ),
            olderResults=snapshots,
        )
        print(json.dumps(result, indent=2, ensure_ascii=True))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine", type=Path)
    p.add_argument("directory", type=Path)
    p.add_argument("seed", type=int)
    p.add_argument("--job", type=int, default=0)
    run(p.parse_args())
