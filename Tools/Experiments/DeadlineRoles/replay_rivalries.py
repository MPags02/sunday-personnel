"""Play the #157 division calendar through the trading deadline, playoffs and year rollover."""
import argparse
from itertools import groupby
from pathlib import Path
import shutil
import sys
import tempfile

from replay import call, fork, read_career, receiver_proposal, session
from replay_schedules import dates, next_season, review, verify_rest


def standings(send):
    fields = {}
    for side in (0, 1):
        field = send("view", screen=f"Playoff picture/{side}")
        fields.update({int(row["key"]): row["cells"] for row in field["rows"]})
    return fields


def relevant_rows(send, state, week):
    page = send("view", screen=f"Schedule/{week}")
    team = state["userClub"]
    games = [g for g in state["schedule"] if g["week"] == week]
    by_id = {int(row["key"]): row for row in page["rows"]}
    assert set(by_id) == {g["id"] for g in games}
    own = next((g for g in games if team in (g["home"], g["away"])), None)
    if own:
        assert int(page["rows"][0]["key"]) == own["id"]
        return page["rows"][0]["cells"]
    assert "has a bye" in page["subtitle"]
    return [page["subtitle"]]


def road_trips(state):
    calendar = [g for g in state["schedule"] if g["week"] <= 18]
    clubs = state["clubs"]
    trips = []
    for team in clubs:
        club = team["id"]
        games = sorted((g for g in calendar if club in (g["home"],g["away"])), key=lambda g:g["week"])
        for home, members in groupby(games, key=lambda g:g["home"] == club):
            group = list(members)
            if not home:
                trips.append((len(group), club, group))
    longest, team, games = max(trips, key=lambda trip: trip[0])
    print("Longest road trip", clubs[team]["name"], longest,
          [(g["week"], clubs[g["home"]]["name"], g["awayScore"], g["homeScore"]) for g in games], flush=True)


def play_finale(send, save, dest, label):
    entering = read_career(save, include_history=False)
    assert entering["week"] == 18
    year = entering["year"]
    print("Week 18 first schedule row", relevant_rows(send, entering, 18), flush=True)
    before = standings(send)
    shutil.copyfile(save, dest / f"{label}-before-finale.career")
    send("week")
    finished = read_career(save, include_history=False)
    assert finished["week"] == 19
    after = standings(send)
    print("Week 18 GM result", relevant_rows(send, finished, 18), flush=True)
    for g in sorted((g for g in finished["schedule"] if g["week"] == 18), key=lambda g:g["id"]):
        away, home = g["away"], g["home"]
        assert away // 4 == home // 4
        print("Division finale",year,before[away],"at",before[home],
              g["awayScore"],g["homeScore"],"to",after[away],after[home],flush=True)
    road_trips(finished)
    send("seasonEnd")
    return finished


def run(engine, dest, reference, old):
    if old:
        opening, save = fork(old, dest)
    else:
        dest.mkdir(parents=True, exist_ok=False)
        with session(engine, dest) as send:
            jobs = send("new", seed=26901)
            send("job", key=jobs["rows"][0]["key"])
            save = dest / (jobs["careerID"] + ".career")
        opening = read_career(save, include_history=False)
        if reference:
            with tempfile.TemporaryDirectory() as folder, session(reference, Path(folder)) as send:
                jobs = send("new", seed=26901)
                send("job", key=jobs["rows"][0]["key"])
                untouched = read_career(Path(folder) / (jobs["careerID"] + ".career"), include_history=False)
            assert all(untouched[k] == opening[k] for k in ("clubs", "offices", "openings", "random"))
            before, after = dates(untouched), dates(opening)
            assert before != after
            assert [(i,h,a) for i,_,h,a in before] == [(i,h,a) for i,_,h,a in after]
    frozen = dates(opening)
    club = opening["userClub"]
    print("Opening club",opening["clubs"][club]["name"],"current year and week",opening["year"],opening["week"],flush=True)
    with session(engine, dest, opening["id"]) as send:
        for _ in range(opening["week"], 9):
            send("week")
        current = read_career(save, include_history=False)
        assert current["week"] == 9 and frozen == dates(current)
        office = send("view", screen="Office")
        print("Deadline week", relevant_rows(send, current, 9), office["subtitle"], flush=True)
        week_nine_rivals = [g for g in current["schedule"] if g["week"] == 9 and g["home"] // 4 == g["away"] // 4]
        print("Week 9 division fixtures", [(g["id"], current["clubs"][g["away"]]["name"],
                                            current["clubs"][g["home"]]["name"]) for g in week_nine_rivals], flush=True)
        last = next(row for row in office["rows"] if row["key"] == "last-game")
        archive = next(a["option"] for a in last["actions"] if a["title"] == "Open game")
        book = send("view", screen=archive)
        first_game = book["title"], book["subtitle"]
        if old:
            desk = send("view", screen="Trade calls")
            offer = next(r for r in desk["rows"] if r["cells"][0] == "Incoming call" and "Lorenzo Ibrahim" in r["detail"])
            print("Accepted offer",offer["detail"].splitlines()[:5],flush=True)
            send("acceptTrade", key=offer["key"],screen="Trade calls")
        else:
            previous = save.read_bytes()
            player, outgoing, room, terms = receiver_proposal(send, club)
            if call(terms, "completeProposal"):
                desk = send("completeProposal", screen=room)
                arrival = next(r for r in desk["rows"] if r["key"] == player)
                print("Completed trade", arrival["cells"], flush=True)
            else:
                assert "needs cap room." in terms["subtitle"], terms["subtitle"]
                assert previous == save.read_bytes()
                send("load", key=opening["id"])
                roster = {r["key"] for r in send("view", screen="Roster")["rows"]}
                assert outgoing in roster and player not in roster
                print("Kept the roster at the deadline", terms["subtitle"], flush=True)
        before = read_career(save, include_history=False)
        send("week")
        verify_rest(before, read_career(save, include_history=False))
        assert "closed" in send("view", screen="Trade calls")["subtitle"].lower()
        for _ in range(10,18):
            send("week")
        first = play_finale(send, save, dest, "first")
        review(first, club)
        assert frozen == dates(first)
        next_season(send)
    with session(engine, dest, opening["id"]) as send:
        second = read_career(save, include_history=False)
        assert second["year"] == first["year"] + 1 and second["week"] == 1
        second_dates = dates(second)
        assert any(4 <= w <= 15 and h // 4 == a // 4 for _,w,h,a in second_dates)
        for _ in range(17):
            send("week")
        final = play_finale(send, save, dest, "second")
        review(final, final["userClub"])
        assert dates(final) == second_dates
    with session(engine, dest, opening["id"]) as send:
        reopened = send("view", screen=archive)
        assert first_game == (reopened["title"], reopened["subtitle"])
        assert any(a["title"] == "Box score" for a in reopened["actions"])
        print("Reopened year-one game", archive, *first_game, flush=True)


if __name__ == "__main__":
    if hasattr(sys.stdout,"reconfigure"):
        sys.stdout.reconfigure(encoding="utf8")
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("empty_output", type=Path)
    cli.add_argument("--old-week-eight", type=Path)
    cli.add_argument("--reference-engine", type=Path)
    args = cli.parse_args()
    run(args.engine.resolve(), args.empty_output.resolve(), args.reference_engine.resolve() if args.reference_engine else None,
        args.old_week_eight)
