"""Replay the same spring market and ensuing season on a supplied Sunday Personnel Windows engine."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parents[3]
SUPPORT = runpy.run_path(str(ROOT / "Windows" / "test-offer-comparison.py"))
ENGINE = SUPPORT["engine"]
READ = SUPPORT["read_career"]

PLAYERS = {1309: "Anton Fuller", 2909: "José Park", 1404: "Troy Buckley"}
# Salary and guarantees in thousands. Each row starts at the identical first spring.
OFFERS = {
    "rivals-only": None,
    "fuller-lower-guarantee": (1309, 20_000, 3, 42_000),
    "fuller-long-security": (1309, 21_500, 3, 58_000),
    "fuller-short-security": (1309, 22_979, 1, 22_979),
    "park-matched-terms": (2909, 17_607, 1, 9_331),
    "buckley-early-market": (1404, 7_990, 1, 7_990),
}


def create_spring(exe, folder):
    folder.mkdir()
    with ENGINE(exe, folder) as send:
        jobs = send("new", seed=77513)
        save = folder / (jobs["careerID"] + ".career")
        send("job", key=jobs["rows"][0]["key"])
        send("seasonEnd")
        send("retention")
        send("freeAgency")
    return save


def player_film(line):
    film = line.get("film", {})
    return {field: line.get(field, 0) for field in
            ("snaps", "targets", "catches", "receivingYards", "rushes", "rushYards")} | {
        field: film.get(field) for field in ("firstReads", "wonWindow", "catchableTargets", "drops")}


def play_through_season_end(send):
    draft = send("draft")
    while draft["phase"] == "Draft":
        draft = send("pick", screen="Scouting", key=draft["rows"][0]["key"])
    send("finishPreseason")
    send("camp")
    send("next")
    send("seasonEnd")


def run_case(exe, original, folder, label, market_only):
    folder.mkdir()
    save = folder / original.name
    shutil.copyfile(original, save)
    opening = READ(save, include_history=False)
    m = opening["market"]
    pool = {p["id"]: p for p in m["freeAgents"]}
    if any(pool.get(pid, {}).get("name") != name for pid, name in PLAYERS.items()):
        raise ValueError("This executable or checkpoint did not produce the seed-77513 opening class.")
    output = {"case": label, "enteringSeason": opening["year"] + 1, "players": {}}
    for pid, name in PLAYERS.items():
        output["players"][pid] = {"name": name, "ageAtSigning": pool[pid]["age"],
                                  "previousSeason": player_film(m["lastSeason"][str(pid)])}
    proposal = OFFERS[label]
    with ENGINE(exe, folder) as send:
        send("load", key=save.stem)
        if proposal:
            pid, annual, years, guaranteed = proposal
            terms = dict(key=str(pid), option="Even", annual=annual, years=years, guaranteed=guaranteed)
            preview = send("previewTerms", **terms)["offerCheck"]
            if not preview["canSubmit"]:
                raise ValueError(preview)
            send("offer", screen="Free agents", **terms)
            output["submitted"] = terms
        for round_number in range(1, 7):
            send("resolve")
            current = READ(save, include_history=False)
            reports = current["market"].get("signings", {})
            results = send("view", screen="Bidding results")
            for pid in PLAYERS:
                data = output["players"][pid]
                report = reports.get(str(pid))
                if ("signing" in data or not report or report["year"] != current["year"] or
                        report["week"] != 23 or report == m.get("signings", {}).get(str(pid))):
                    continue
                club = current["clubs"][report["club"]]
                assert any(p["id"] == pid for p in club["players"])
                data["signing"] = {"round": round_number, "club": club["name"], "contract": report["terms"],
                                   "bidders": report["bidders"], "reason": report["reason"]}
                if report["club"] != current["userClub"] or not proposal or pid != proposal[0]:
                    continue
                row = next((r for r in results["rows"] if r["key"] == str(pid)), {})
                place = next((a for a in row.get("actions", []) if a["code"] == "placeSigning"), None)
                if place:
                    send("placeSigning", screen="Bidding results", key=str(pid), option=place["option"])
                    data["GMDepthChoice"] = place["title"]
        if market_only:
            return output
        play_through_season_end(send)
        send("load", key=save.stem)
        final = READ(save)
        output["completedFixtures"] = sum(g.get("homeScore") is not None for g in final["schedule"])
        for pid in PLAYERS:
            lines = [s for s in final["playerHistory"].get(str(pid), []) if s["year"] == final["year"]]
            output["players"][pid]["nextSeason"] = [
                {"club": final["clubs"][s["club"]]["name"], **player_film(s["line"])} for s in lines]
            output["players"][pid]["remainingTerms"] = final["market"]["contracts"].get(str(pid))
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--source-engine", type=Path, help="Executable that originally generated the initial 2026 season.")
    parser.add_argument("--opening", type=Path, help="Optional untouched seed-77513 first-spring .career checkpoint.")
    parser.add_argument("--case", action="append", choices=OFFERS, help="Repeat to select multiple scenarios.")
    parser.add_argument("--market-only", action="store_true", help="Stop after all six ordinary bidding rounds.")
    args = parser.parse_args()
    exe = args.engine.resolve(strict=True)
    with TemporaryDirectory() as directory:
        workspace = Path(directory)
        source = args.source_engine.resolve(strict=True) if args.source_engine else exe
        save = args.opening.resolve(strict=True) if args.opening else create_spring(source, workspace / "opening")
        for label in args.case or OFFERS:
            result = run_case(exe, save, workspace / label, label, args.market_only)
            print(json.dumps(result, ensure_ascii=False, sort_keys=True), flush=True)


if __name__ == "__main__":
    main()
