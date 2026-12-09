"""Exercise the shipped Windows engine in an isolated career directory."""
import json
import os
import plistlib
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Tools"))
from audit_simulation import restore_vault


def saved_career(data):
    """The whole career in a save of any version: live state, completed seasons and player history."""
    envelope = plistlib.loads(data)
    if "dynasty" not in envelope:
        return envelope["career"]
    career = plistlib.loads(envelope["dynasty"]["live"])
    if "vault" in envelope["dynasty"]:
        restore_vault(career, plistlib.loads(envelope["dynasty"]["vault"]))
    career["playerHistory"] = {}
    for page in envelope["dynasty"]["pages"]:
        career["playerHistory"].update(plistlib.loads(page))
    return career


def check_rival_receiving_history(rows, history, clubs):
    checked = 0
    for row in rows:
        if row.get("card", {}).get("position") != "WR":
            continue
        for season in history.get(row["key"], []):
            line = season["line"]
            if line["targets"] == 0 or len(season.get("splits", {})) > 1:
                continue
            heading = f"{season['year']} · {clubs[season['club']]['name']}"
            note = next(note for note in row["careerNotes"] if note.splitlines()[0] == heading)
            assert f"{line['catches']}/{line['targets']} rec/tgt" in note.splitlines()[1]
            assert f"{line['receivingYards']} rec yd" in note.splitlines()[1]
            checked += 1
    return checked


def check_skill_production(rows, lines, year):
    displayed = 0
    for row in rows:
        if row["card"]["position"] not in ("RB", "TE", "WR"):
            continue
        stats = lines.get(row["key"], {})
        carries, targets = stats.get("rushes", 0), stats.get("targets", 0)
        dated = [part for part in row["detail"].splitlines() if part.startswith(f"{year} · ")]
        return_prefixes = (f"{year} · Kick returns · ", f"{year} · Punt returns · ")
        return_film = [part for part in dated if part.startswith(return_prefixes)]
        if return_film:
            returns = []
            for unit, label in (("kickoffs", "Kick returns"), ("punts", "Punt returns")):
                line = stats.get("returnBreakdown", {}).get(unit, {})
                if line.get("attempts", 0):
                    fact = f"{label} · {line['attempts']} for {line['yards']} yd"
                    if line.get("touchdowns", 0):
                        fact += f" · {line['touchdowns']} TD"
                    returns.append(fact)
            assert return_film == [f"{year} · " + " · ".join(returns)], row["cells"][0]
        summary = [part for part in dated if not part.startswith(return_prefixes)]
        assert "0 targets · 0 catches · 0 receiving yards · 0 rushing yards" not in row["detail"]
        if not (carries or targets):
            assert not summary
            continue
        assert len(summary) == 1
        assert (f'{stats.get("rushYards", 0)} rush yd' in summary[0]) == bool(carries)
        assert (f'{stats.get("catches", 0)}/{targets} rec/tgt' in summary[0]) == bool(targets)
        assert (f'{stats.get("receivingYards", 0)} rec yd' in summary[0]) == bool(targets)
        displayed += 1
    return displayed


def check_corner_profiles(rows, lines, year):
    displayed = 0
    for row in rows:
        if row["card"]["position"] != "CB":
            continue
        film = lines.get(row["key"], {}).get("film", {})
        duties = film.get("assignments", {})
        reads = film.get("coverageReads", 0)
        second = duties.get("secondCoverage", {}).get("reads", 0)
        outlets = duties.get("checkdowns", {}).get("targets", 0)
        profile = row["detail"]
        if not (reads or second or outlets):
            assert "contractEvidence" not in row["reports"]
            assert "First-read targets ·" not in profile
            continue
        displayed += 1
        assert (f"{year} · First read" in profile or f"{year} · Second-read coverage" in profile
                or f"{year} · Checkdown coverage" in profile) and row["reports"]["contractEvidence"]
        assert "open windows expected against an average defender" not in profile and "1 takeaways" not in profile
        assert profile.count("Second-read coverage ·") == int(second > 0)
        assert profile.count("First-read targets ·") == int(reads > 0)
        first = [part for part in profile.splitlines() if part.startswith((f"{year} · First reads ·", f"{year} · First read ·"))]
        assert sum(part.count(" expected") for part in first) == int(duties.get("coverageReference", {}).get("reads", 0) > 1 and reads > 0)
        if reads > 1:
            assert f'First reads · {film.get("openWindowsAllowed", 0)}/{reads} open' in profile
        elif reads == 1:
            assert "First read · " in profile and "1/1 open" not in profile
        targets = film.get("timesTargeted", 0)
        if targets and reads:
            assert f'First-read targets · {film.get("catchesAllowed", 0)}/{targets} caught' in profile
    return displayed


def check_linebacker_and_safety_profiles(rows, lines, year, *, preseason=None, preseason_year=None):
    displayed = 0
    for row in rows:
        if row["card"]["position"] not in ("LB", "S"):
            continue
        stats = lines.get(row["key"], {})
        report = row["reports"]
        headline = report.get("profileHeadline", "")
        if not stats.get("snaps"):
            if headline:
                assert preseason_year is not None and headline.startswith(f"{preseason_year} preseason · ")
                assert (preseason or {}).get(row["key"], {}).get("snaps", 0) > 0
            continue
        assert headline.startswith(f"{year} regular season · ")
        assert report.get("contractEvidence") and report.get("seasonStats")
        assert "open windows expected against an average defender" not in row["detail"]
        teams = stats.get("specialSnaps", 0)
        defense = stats["snaps"] - teams
        film = stats.get("film", {})
        calls = film.get("assignments", {})
        reads = film.get("coverageReads", 0)
        covered = reads + calls.get("secondCoverage", {}).get("reads", 0) + calls.get("checkdowns", {}).get("targets", 0)
        rushes = film.get("rushOpportunities", 0)
        run = stats.get("runContacts", {})
        contacts = run.get("contacts", 0)
        if teams > defense:
            assert f"{teams} special teams" in headline and f"{defense} on defense" in headline
            assert "Special teams · " not in row["detail"]
        elif contacts > max(rushes, covered):
            assert f'{run["stops"]}/{contacts} first-contact stops' in headline
        elif rushes > max(contacts, covered):
            assert f'{rushes} charted pass rush' in headline
            assert f'{stats["pressures"]} pressure' in headline
        elif covered > max(contacts, rushes):
            interceptions = stats.get("interceptionsMade", 0)
            defended = interceptions + stats.get("passBreakups", 0)
            if stats.get("coverageCharted") and defended:
                assert f"{interceptions} INT · {defended} PD" in headline
            assert any(label in headline + row["detail"] for label in
                       ("First read", "Second-read coverage", "Checkdown targets"))
        if reads > 1:
            assert any("first-read windows allowed" in fact for fact in report["seasonStats"])
        displayed += 1
    return displayed


def test_free_agent_grades_after_hiring_a_scout(send):
    career = send("openingScenario", seed=67304)
    send("job", key=career["rows"][0]["key"])

    def displayed_grades():
        rows = send("view", screen="Free agents")["rows"]
        ranks = []
        for row in rows:
            grade = row["cells"][2]
            low, high = map(int, grade.split("–"))
            assert 30 <= low < high <= 99 and grade == row["card"]["grade"]
            assert row["card"]["gradeLabel"] == "Scout range"
            assert row["detail"].startswith(row["cells"][3] + " · ")
            ranks.append((low + high, low, -int(row["key"])))
        assert ranks == sorted(ranks, reverse=True)
        return {row["key"]: row["card"]["grade"] for row in rows}

    before = displayed_grades()
    staff = send("view", screen="Staff")["rows"]
    scout = next(row for row in staff if row["cells"][:3] == ["Garrett Gray", "Scouting director", "Available"])
    send("hire", screen="Staff", key=scout["key"], option="Scouting director")
    send("load", key=career["careerID"])
    after = displayed_grades()
    assert before.keys() == after.keys()
    assert any(before[key] != after[key] for key in before)


def test_spring_offer_describes_the_coachs_actual_opening(send):
    # Whether a spring market holds a contested starting job with a named incumbent depends on how each saved league's
    # season plays out, so try the saved leagues in turn and check the first market that offers one.
    for seed in (45173, 83801, 83802, 83803, 67304):
        jobs = send("openingScenario", seed=seed)
        send("job", key=jobs["rows"][0]["key"])
        send("seasonEnd")
        send("retention")
        send("freeAgency")
        send("load", key=jobs["careerID"])
        board = send("view", screen="Free agents")
        for player in board["rows"]:
            if player["cells"][3] != "Competing to start":
                continue
            terms = dict(key=player["key"], annual=1300, years=1, guaranteed=1300, option="Even")
            base = send("previewTerms", **terms)["context"].splitlines()
            incumbent_line = next((line for line in base if line.startswith("Coach leans toward ")), None)
            if not incumbent_line:
                continue
            # The line reads "Coach leans toward NAME · RANGE OVR", matching the end of his release label.
            incumbent = incumbent_line.removeprefix("Coach leans toward ")
            assert incumbent.endswith(" OVR"), incumbent_line
            choices = send("releaseOptions", key=player["key"])["rows"]
            release = next((choice for choice in choices if choice["cells"][0].endswith(f" · {incumbent}")), None)
            if not release:
                continue
            promotion = send("previewTerms", **terms, releasing=int(release["key"]))["context"].splitlines()
            if "Projected job · Starter workload" not in promotion:
                continue

            # The coach's preferred incumbent can change as players develop in different careers.
            # Check the named matchup the cap preview actually projects for this spring.
            keep = next(choice for choice in choices if not choice["key"])
            assert "Projected job · Competing to start" in base and incumbent_line in keep["detail"].splitlines()
            assert "Projected job · Competing to start" in keep["detail"].splitlines()
            assert "Projected job · Starter workload" in release["detail"].splitlines()
            assert incumbent_line not in release["detail"].splitlines() and incumbent_line not in promotion
            for other in choices:
                if not other["key"] or other == release or not other["cells"][0].startswith(player["cells"][1]):
                    continue
                unchanged = send("previewTerms", **terms, releasing=int(other["key"]))["context"].splitlines()
                if incumbent_line in unchanged and "Projected job · Competing to start" in unchanged:
                    assert incumbent_line in other["detail"].splitlines()
                    assert "Projected job · Competing to start" in other["detail"].splitlines()
                    return
    raise AssertionError("The spring market offered no testable starting job with a named incumbent and reserve.")


def test_role_confidence(send):
    jobs = send("openingScenario", seed=85391)
    send("job", key=jobs["rows"][0]["key"])
    board = send("view", screen="Scouting")
    prospect = next(r for r in board["rows"] if r["scouting"]["name"] == "Hassan Stokes")
    assert all("twoYearChange" not in rating for rating in prospect["scouting"]["ratings"])
    key = prospect["key"]
    send("film", screen="Scouting", key=key, option="Possession receiver")
    send("workout", screen="Scouting", key=key)
    filed = send("interview", screen="Scouting", key=key)
    ratings = next(r["scouting"]["ratings"] for r in filed["rows"] if r["key"] == key)
    assert any("twoYearChange" in rating for rating in ratings)
    # Growth is projected only from the club's own read; an unscouted rating shows the public tape range (#559).
    assert all(("twoYearChange" in rating) == ("low" in rating and not rating.get("publicTape")) for rating in ratings)
    for role, confidence in [("Possession receiver", "Well supported"), ("Field stretcher", "Limited evidence")]:
        send("boardRole", screen="Scouting", key=key, option=role)
        send("load", key=jobs["careerID"])
        page = send("view", screen="Scouting")
        report = next(r["scouting"] for r in page["rows"] if r["key"] == key)
        assert sorted(report["ratings"], key=lambda r: r["id"]) == sorted(ratings, key=lambda r: r["id"])
        assert report["ratings"][0]["label"] == ("Catching" if role == "Possession receiver" else "Speed")
        assert report["brief"]["role"] == report["boardRole"] == role
        assert next(r["confidence"] for r in report["roles"] if r["name"] == role) == confidence
        assert report["confidence"] == "Developing"


def test_injury_return(send, saves):
    page = send("openingScenario", seed=83801)
    save = page["careerID"]
    send("job", key=page["rows"][0]["key"])
    board = send("view", screen="Scouting")
    linebackers = [r for r in board["rows"] if r["scouting"]["position"] == "LB"]
    role = "Run-fit linebacker"
    def run_chart(row):
        return next(chart for chart in row["scouting"]["roles"] if chart["name"] == role)
    target = max(linebackers, key=lambda p: run_chart(p)["reps"])
    assert run_chart(target)["reps"] > 0 and all(x.get("publicTape") for x in target["scouting"]["ratings"])
    assignment = next(a for a in target["actions"] if a.get("option") == role and a["code"] == "film")
    assert assignment["coverage"][0] == "First look · Play recognition"
    seen = send("film", screen="Scouting", key=target["key"], option=role)
    report = next(r["scouting"] for r in seen["rows"] if r["key"] == target["key"])
    measured = [x for x in report["ratings"] if not x.get("publicTape")]
    assert len(measured) == 1 and measured[0]["label"] == "Play recognition" and measured[0]["low"] < measured[0]["high"]
    visit = report["visits"][0]
    assert "first contacts" in visit["finding"] and any("Stopped at first contact" in x for x in visit["contactEvidence"])
    # Exercise a naturally injured starter with an available same-position replacement.
    def find_injured_starter():
        for _ in range(9):
            send("week")
            roster = send("view", screen="Roster")["rows"]
            injured = [p for p in roster if p["cells"][1].endswith("1") and any(a["code"] == "ir" for a in p["actions"])]
            if injured:
                with (saves / (save + ".career")).open("rb") as file:
                    state = saved_career(file.read())
                active = state["clubs"][state["userClub"]]["players"]
                horizon = min(10, 18 - state["week"])
                returning = {str(p["id"]) for p in active if 0 < p["weeksOut"] <= horizon}
                free = send("view", screen="Free agents")["rows"]
                for player in injured:
                    if player["key"] not in returning:
                        continue
                    position = player["cells"][1][:-1]
                    fill = next((p for p in free if p["cells"][1] == position and any(a["code"] == "practice" for a in p["actions"])), None)
                    if fill:
                        return player, fill
        return None

    def find_returning_starter():
        eligible = find_injured_starter()
        if not eligible:
            return None
        starter, fill = eligible
        key = starter["key"]
        save_path = saves / (save + ".career")
        state = saved_career(save_path.read_bytes())
        send("ir", key=key)
        send("practice", key=fill["key"])
        # The free agent showed the staff's range; once he joins the practice squad the club knows him exactly (#239).
        assert fill["card"]["gradeLabel"] == "Scout range"
        def check_signing_range(screen):
            card = next(row["card"] for row in send("view", screen=screen)["rows"] if row["key"] == fill["key"])
            assert card["gradeLabel"] == "Known OVR" and card["grade"].isdigit(), card

        check_signing_range("Reserves")
        send("activate", key=fill["key"])
        check_signing_range("Roster")
        # Recovery estimates can slip. Check the Office on the actual clearance week.
        for _ in range(18 - state["week"]):
            office = send("week")
            state = saved_career(save_path.read_bytes())
            reserves = state["market"]["reserves"]["injured"][str(state["userClub"])]
            recovering = next(p for p in reserves if str(p["id"]) == key)
            # A player placed in season returns once he is cleared and his club has played four games (#334).
            placed = state["market"]["reserves"]["injuredReserveSeason"]["placements"][key]["firstWeek"]
            served = sum(1 for f in state["schedule"] if f.get("homeScore") is not None and f["week"] >= placed
                         and state["userClub"] in (f["home"], f["away"]))
            if recovering["weeksOut"] == 0 and served >= 4:
                assert office["actions"][0].get("option") == "IR return/" + key
                return starter, fill
            # Cleared too soon to come back: the Office does not offer a return yet.
            assert all(a.get("option") != "IR return/" + key for a in office["actions"])
        return None

    eligible = find_returning_starter()
    for seed in range(83802, 83807):
        if eligible:
            break
        page = send("openingScenario", seed=seed)
        save = page["careerID"]
        send("job", key=page["rows"][0]["key"])
        eligible = find_returning_starter()
    assert eligible, "No IR starter cleared in-season with a practice-squad replacement in six opening schedules"
    starter, fill = eligible
    key, slot = starter["key"], starter["cells"][1]
    position = slot[:-1]
    route = "IR return/" + key
    healthy = next(r for r in send("view", screen="Reserves")["rows"] if r["key"] == key)
    assert healthy["actions"][0].get("option") == route
    save_path = saves / (save + ".career")
    before = save_path.read_bytes()
    review = send("view", screen=route)
    assert f"Previously {slot}" in review["subtitle"] and "53/53" in review["subtitle"]
    temp = next(r for r in review["rows"] if r["key"] == fill["key"])
    # The promoted practice player earned his first active week's guarantee before the starter returned.
    ledger = saved_career(before)["market"]
    assert ledger["contracts"][fill["key"]]["guaranteed"] == 0
    # The returning starter is named with the club's overall (#260).
    assert temp["cells"][2] == "$0" and f"{starter['cells'][0]} (" in temp["detail"] and f"OVR) returns at {slot}" in temp["detail"]
    send("view", screen="Reserves")
    send("load", key=save)
    assert save_path.read_bytes() == before
    other = send("view", screen=next(a["option"] for a in review["actions"] if a["title"] == "All positions"))
    cut = next(r for r in other["rows"] if r["cells"][1].rstrip("0123456789") != position and r["actions"])
    choice = cut["actions"][0]
    assert starter["cells"][0] in choice["confirm"] and cut["cells"][0] in choice["confirm"]
    after = send(choice["code"], screen=other["screen"], key=cut["key"], option=choice["option"])
    by_id = {p["key"]: p for p in after["rows"]}
    assert len(by_id) == 53 and by_id[key]["cells"][1] == slot
    assert fill["key"] in by_id and cut["key"] not in by_id
    print(f"{starter['cells'][0]} returned to {slot} after releasing {cut['cells'][0]}. {fill['cells'][0]} stayed on the roster.", flush=True)


def test(engine, saves):
    env = dict(os.environ, SUNDAY_PERSONNEL_SAVES=str(saves), PATH=os.environ["SystemRoot"] + r"\System32")

    def launch():
        return subprocess.Popen([engine], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                text=True, encoding="utf-8", env=env)

    def send(action, **params):
        if action == "openingScenario":
            # These named bids, IR returns and scouting checks begin from saved pre-history leagues.
            archive = Path(__file__).resolve().parents[1] / "Compatibility/WindowsOpeningScenarios.zip"
            with ZipFile(archive) as stored:
                prefix = str(params["seed"]) + "/"
                name, = (entry for entry in stored.namelist() if entry.startswith(prefix))
                career = saves / Path(name).name
                career.write_bytes(stored.read(name))
            return send("load", key=career.stem)
        proc.stdin.write(json.dumps(dict(action=action, **params)) + "\n")
        proc.stdin.flush()
        page = json.loads(proc.stdout.readline())
        assert "error" not in page, (action, page)
        return page

    def stop():
        proc.stdin.close()
        assert proc.wait(timeout=30) == 0

    art = json.loads((Path(__file__).resolve().parents[1] / "App/Assets.xcassets/PlayerArt.dataset/parts.json").read_text())

    def identity(portrait):
        features = {k: v for k, v in portrait["colors"].items() if k not in {"kit", "kitDark", "trim"}}
        return json.dumps([portrait["layers"], features], sort_keys=True)

    proc = launch()
    try:
        assert not send("shelf")["rows"]
        page = send("openingScenario", seed=31)
        career = page["careerID"]
        user = int(page["rows"][0]["key"])
        interview = send("view", screen=f"Interview/{user}")
        assert interview["rows"][0]["key"] == "offer" and "cap room" in interview["rows"][0]["detail"]
        assert any(row.get("card") for row in interview["rows"])
        assert not any(row.get("actions") for row in interview["rows"])
        assert len(send("view", screen="Office")["rows"]) == 3
        page = send("job", screen=f"Interview/{user}", option=str(user))
        assert page["phase"] == "Season"
        for room in ("Roster", "Free agents"):
            assert check_skill_production(send("view", screen=room)["rows"], {}, page["year"]) == 0
        opening_roster = send("view", screen="Roster")["rows"]
        assert check_corner_profiles(opening_roster, {}, page["year"]) == 0
        assert check_linebacker_and_safety_profiles(opening_roster, {}, page["year"]) == 0
        matchup_link = next(a for row in page["rows"] for a in row["actions"] if a["title"] == "Open matchup brief")
        matchup = send("view", screen=matchup_link["option"])
        assert matchup["subtitle"].endswith(page["subtitle"].split(" · ")[-1].strip())
        rival_file = next(a["option"] for a in matchup["actions"] if a["title"] == "Opponent report")
        matchups = {row["cells"][0]: row for row in matchup["rows"]}
        for assignment, destination in [("Blocker", "Roster"), ("Rusher", rival_file),
                                        ("Receiver", "Roster"), ("Corner", rival_file)]:
            row = matchups[assignment]
            link, = row["actions"]
            assert link["code"] == "focus" and link["option"] == destination
            player = next(p for p in send("view", screen=destination)["rows"] if p["key"] == row["key"])
            assert row["cells"][1].startswith(player["card"]["name"] + " · ")
        assert "Planned extra protection" in matchups["Our offense"]["detail"]
        assert "Base blitz calls" in matchups["Their defense"]["detail"]
        free = send("view", screen="Free agents")["rows"][0]
        options = send("releaseOptions", key=free["key"])
        assert "full" in options["subtitle"] and options["rows"][0]["key"] == ""
        receiver = next(r for r in send("view", screen="Free agents")["rows"] if r["cells"][1] == "WR")
        spots = send("releaseOptions", key=receiver["key"])["rows"]
        qbs = [r for r in spots if r["cells"][0].startswith(("QB1 ·", "QB2 ·"))]
        starter = next(r for r in qbs if r["cells"][0].startswith("QB1"))
        backup = next(r for r in qbs if r["cells"][0].startswith("QB2"))
        starter_name = starter["cells"][0].split(" · ")[1]
        backup_name = backup["cells"][0].split(" · ")[1]
        assert "Projected QB · " + starter_name in spots[0]["detail"]
        assert "Projected QB · " + backup_name in starter["detail"]
        preview = send("previewTerms", screen="Free agents", key=receiver["key"], releasing=int(starter["key"]),
                       annual=750, guaranteed=750, years=1, option="Even")
        no_exit = send("previewTerms", screen="Free agents", key=receiver["key"],
                       annual=750, guaranteed=750, years=1, option="Even")
        assert "Choose a player to release" in no_exit["subtitle"] and "Choose a player" not in preview["subtitle"]
        assert not no_exit["offerCheck"]["canSubmit"] and "Choose a player to release" in no_exit["offerCheck"]["summary"]
        assert preview["offerCheck"]["canSubmit"] and "Choose a player" not in preview["offerCheck"]["summary"]
        assert "Projected QB · " + backup_name in preview["context"]
        assignment = next(line.removeprefix("Projected assignment · ") for line in receiver["detail"].splitlines()
                          if line.startswith("Projected assignment · "))
        assert "Projected role · " + assignment in preview["context"].splitlines()
        assert any(" · HC " in line or " · OC " in line for line in preview["context"].splitlines())
        for term in ("Per 100 base plays", "first read on every pass", "open route", "five blockers vs. four rushers", "Agent priority"):
            assert term in preview["context"], (term, preview["context"])
        reserve = options["rows"][1]
        assert "still guaranteed" in reserve["detail"] and "healthy at" in reserve["detail"]
        send("offer", screen="Free agents", key=free["key"], annual=750, years=1, guaranteed=750, option="Even", releasing=int(reserve["key"]))
        stop()
        proc = launch()
        send("load", key=career)
        pending_bid = send("view", screen="Pending offers")["rows"][0]
        assert next(a["releasing"] for a in pending_bid["actions"] if a["code"] == "offer") == int(reserve["key"])
        assert reserve["cells"][0].split(" · ")[1] in pending_bid["detail"]
        send("withdraw", screen="Pending offers", key=free["key"])
        assert any(row["key"] == reserve["key"] for row in send("view", screen="Roster")["rows"])
        assert send("view", screen="Staff")["rows"][0]["cells"][2] == "Your club"
        calls = send("view", screen="Trade calls")
        assert any(row["cells"][0] == "Draft pick" for row in calls["rows"])
        rival = (user + 1) % 32
        # The trade finder (#464): every club answers a shopped player, the best offer opens as a proposal the club
        # would sign, and a rival player comes with a price and the picks that would get him.
        assert any(a.get("option") == "Trade finder" for a in calls["actions"])
        shop = next(a["option"] for r in send("view", screen="Roster")["rows"] for a in r["actions"]
                    if str(a.get("option", "")).startswith("Shop/player/"))
        offers = send("view", screen=shop)
        assert offers["columns"] == ["Offer", "Club", "Value to you"] and len(offers["rows"]) == 31
        best = next(r for r in offers["rows"] if r["actions"] and r["key"] != str(rival))
        assert best["actions"][0]["code"] == "tradeOffer" and "cap room" in best["detail"]
        opened = send("tradeOffer", screen=shop, key=best["key"])
        assert opened["screen"] == f"Trade/{best['key']}" and any(a["code"] == "completeProposal" for a in opened["actions"])
        swap = send("view", screen=shop + "/WR")
        assert all(" OVR" in r["cells"][0] for r in swap["rows"] if r["actions"])
        finder = send("view", screen="Trade finder")
        assert finder["columns"] == ["Player", "Club", "Contract", "Asking price"] and len(finder["rows"]) > 1000
        assert any(" · Franchise" in r["cells"][2] for r in finder["rows"])
        wanted = next(r for r in finder["rows"] if r["actions"][0]["option"] != str(rival) and " · Franchise" not in r["cells"][2])
        partner = wanted["actions"][0]["option"]
        asked = send("tradeTarget", screen="Trade finder", option=partner, key=wanted["key"])
        assert any(a["code"] == "tradeAsk" for a in asked["actions"])
        answer = send("tradeAsk", screen=f"Trade/{partner}")
        assert "would do it" in answer["notice"] and any(r["cells"][2] == "Send" for r in answer["rows"])
        assert any(a["code"] == "completeProposal" for a in answer["actions"]) or "First:" in answer["notice"]
        route = f"Trade/{rival}"
        club = send("view", screen=f"Club/{rival}")
        assert any(r["key"] == "Draft capital" for r in club["rows"])
        target = next(r for r in club["rows"] if "card" in r)
        draft_offer = send("tradeTarget", screen=club["screen"], option=str(rival), key=target["key"])
        assert any(r["cells"][2] == "Receive" and r["cells"][0].startswith(target["card"]["name"] + " · ") for r in draft_offer["rows"])
        send("removeTradeAsset", screen=route, key=f"{rival}/player/{target['key']}")
        picks = send("view", screen=route)["rows"]
        def pick(owner, rd):
            return next(r["key"] for r in picks if r["key"].startswith(f"{owner}/pick/") and r["cells"][0].startswith(f"2029 R{rd} "))
        give, get = pick(user,1), pick(rival,6)
        send("addTradeAsset", screen=route, key=get)
        proposal = send("addTradeAsset", screen=route, key=give)
        assert any(a["code"] == "completeProposal" for a in proposal["actions"])
        completed = send("completeProposal", screen=route)
        assert "2029 R1" in next(r["detail"] for r in completed["rows"] if r["key"] == "Recent moves")
        reopened = send("view", screen=route)["rows"]
        given_id = give.split("/")[-1]
        assert any(r["key"] == f"{rival}/pick/{given_id}" for r in reopened)
        assert send("view", screen="Reserves")["screen"] == "Reserves"
        qbs = [r for r in send("view", screen="Roster")["rows"] if r["cells"][1].startswith("QB")]
        roster = send("view", screen="Roster")["rows"]
        eligible = next(r for r in roster if any(a["code"] == "extend" for a in r["actions"]))
        signed = saved_career((saves / (career + ".career")).read_bytes())["market"]["contracts"][eligible["key"]]
        first_year = 2026 + len(signed["salaries"])
        extension = send("previewTerms", screen="Roster", key=eligible["key"], annual=2000, years=2, guaranteed=3000, option="Front-loaded")
        assert [r["key"] for r in extension["rows"]] == [str(first_year), str(first_year + 1)]
        assert extension["rows"][0]["cells"][1::2] == ["$2,400,000", "$600,000"]
        assert extension["offerCheck"]["summary"].startswith(f"{first_year} cap charge $2,400,000")
        qb = qbs[1]["key"]
        page = send("raise", screen="Roster", key=qb)
        assert next(r for r in page["rows"] if r["key"] == qb)["cells"][1] == "QB1"
        # Auto sort (#586) is offered while the chart is out of order, and one use puts it in order.
        for position in ("WR", "CB", "LB", "OG", "S", "EDGE", "DT", "RB"):
            if any(a["code"] == "sortDepth" for a in page["actions"]):
                break
            group = [r for r in page["rows"] if r["cells"][1].startswith(position)]
            page = send("raise", screen="Roster", key=group[-1]["key"])
        sort = next(a for a in page["actions"] if a["code"] == "sortDepth")
        assert "replaces the order you set by hand" in sort["confirm"]
        before = sorted(r["key"] for r in page["rows"])
        page = send("sortDepth", screen="Roster")
        assert sorted(r["key"] for r in page["rows"]) == before
        assert all(a["code"] != "sortDepth" for a in page["actions"])
        # The later checks follow the quarterback promoted by hand.
        if next(r for r in page["rows"] if r["key"] == qb)["cells"][1] != "QB1":
            send("raise", screen="Roster", key=qb)
        board = send("view", screen="Scouting")["rows"]
        portraits = [r["card"]["portrait"] for r in board]
        assert len({identity(p) for p in portraits}) == len(board)
        for portrait in portraits:
            for layer in portrait["layers"]:
                assert all(shape["ink"] in portrait["colors"] for shape in art[layer["part"]])
                assert "clip" not in layer or layer["clip"] in art
        prospect = next(r for r in board if r["scouting"]["position"] == "QB")
        card = prospect["scouting"]
        other = next(r for r in board if r["scouting"]["position"] == "QB" and r["key"] != prospect["key"])
        save_path = saves / (career + ".career")
        before_report = save_path.read_bytes()
        projected = send("projectPasser", key=prospect["key"], option=other["key"])
        assert projected["columns"][1:] == [card["name"], other["scouting"]["name"]]
        assert [c["portrait"] for c in projected["comparisonCards"]] == [prospect["card"]["portrait"], other["card"]["portrait"]]
        assert "practice calls against" in projected["subtitle"] and "broad estimate" in projected["context"]
        assert projected == send("projectPasser", key=prospect["key"], option=other["key"])
        mobility = next(row for row in projected["rows"] if row["cells"][0] == "Scrambles / 100 dropbacks · yards per scramble")
        for cell in mobility["cells"][1:]:
            rate, gain = cell.split(" / ")
            assert 0 <= float(rate) <= 100
            assert float(gain) >= 0 if gain != "none" else float(rate) == 0
        late = next(row for row in projected["rows"] if row["cells"][0] == "Second read / 100 · throws / pressures")
        assert all(all(float(value) > 0 for value in pair.split(" / ")) for pair in late["cells"][1:])
        assert before_report == save_path.read_bytes()
        def ratings(card):
            # The club's own scouted ratings. An unscouted rating shows the wide public tape range (#559).
            return {r["label"]: r for r in card["ratings"] if "low" in r and not r.get("publicTape")}
        assert all(not ratings(r["scouting"]) for r in board)
        assert all(r.get("publicTape") and 25 <= r["low"] < r["high"] <= 99 and r["evidence"].startswith("Public tape")
                   for row in board for r in row["scouting"]["ratings"])
        for row in board:
            for role in row["scouting"]["roles"]:
                if role["name"] == "Backfield protection":
                    # The immutable 2026 scenario predates charting college pickups.
                    assert row["scouting"]["position"] == "RB" and "reps" not in role and "inventory" not in role
                    assert not any(a["code"] == "film" and a.get("option") == role["name"] for a in row["actions"])
                else:
                    assert role["inventory"].startswith(str(role["reps"]) + " ")
        scheme = next(r for r in card["roles"] if r["teamRole"])
        assert prospect["cells"][3] == f"{scheme['low']}–{scheme['high']}"
        page = send("film", screen="Scouting", key=prospect["key"], option="Vertical passer")
        assert "2 scouting visits" in page["subtitle"]
        scouted = next(r["scouting"] for r in page["rows"] if r["key"] == prospect["key"])
        prospect_after = next(r for r in page["rows"] if r["key"] == prospect["key"])
        workout = next(a for a in prospect_after["actions"] if a["code"] == "workout")
        assert workout["coverage"] == ["First look · Mobility, Stamina", "Cross-check · Arm strength"]
        timing = next(a for a in prospect_after["actions"] if a.get("option") == "Timing passer")
        assert timing["coverage"] == ["First look · Coverage processing", "Cross-check · Ball placement"]
        assert len(scouted["visits"]) == 1 and scouted["visits"][0]["finding"]
        vertical = next(role for role in card["roles"] if role["name"] == "Vertical passer")
        summary = scouted["visits"][0]["finding"].splitlines()[0]
        assignment, record = summary.split(" · ")
        wins, sample = record.removesuffix(" wins").split("/")
        assert assignment == "Downfield throws" and 0 <= int(wins) <= int(sample) == vertical["reps"]
        film = ratings(scouted)
        assert set(film) == {"Arm strength", "Ball placement"}
        page = send("interview", screen="Scouting", key=prospect["key"])
        interview = ratings(next(r["scouting"] for r in page["rows"] if r["key"] == prospect["key"]))
        assert {k:v for k,v in interview.items() if k != "Coverage processing"} == film
        assert interview["Coverage processing"]["evidence"] == "Interview"
        page = send("workout", screen="Scouting", key=prospect["key"])
        final_ratings = ratings(next(r["scouting"] for r in page["rows"] if r["key"] == prospect["key"]))
        assert {"Mobility", "Stamina"} <= final_ratings.keys()
        assert final_ratings["Ball placement"] == film["Ball placement"]
        assert final_ratings["Coverage processing"] == interview["Coverage processing"]
        assert all(25 <= v["low"] < v["high"] <= 99 for v in final_ratings.values())
        assert "Position workout" in final_ratings["Arm strength"]["evidence"]
        updated = send("projectPasser", key=prospect["key"])
        assert "all four passing skills" in updated["context"] and "Current QB1" in updated["context"]
        send("pin", screen="Scouting", key=prospect["key"])
        send("week")
        back = next(r for r in board if r["scouting"]["position"] == "RB")
        assignment = next(a for a in back["actions"] if a["code"] == "film" and a["option"] == "Zone runner")
        assert any("presses a block" in s for s in assignment["coverage"])
        studied = send("film", screen="Scouting", key=back["key"], option=assignment["option"])
        timing = next(r for r in studied["rows"] if r["key"] == back["key"])["scouting"]["visits"][-1]["timing"]
        assert [item["label"] for item in timing] == ["Pressed a developing block", "Hit an open crease", "Got downhill vs. penetration"]
        assert all("/" in item["value"] or item["value"] == "No reps" for item in timing)
        roster_film = send("view", screen="Roster")["rows"]
        film = send("view", screen="Film")
        assert len(film["rows"]) > 30
        assert any(any(s.startswith("Runner's read: ") for s in r.get("snapChart", [])) for r in film["rows"])
        with (saves / (career + ".career")).open("rb") as file:
            saved_game = saved_career(file.read())
            played = saved_game["latestGame"]
        assert check_skill_production(roster_film, saved_game["statistics"], saved_game["year"]) > 0
        assert check_corner_profiles(roster_film, saved_game["statistics"], saved_game["year"]) > 0
        assert check_linebacker_and_safety_profiles(roster_film, saved_game["statistics"], saved_game["year"]) > 0
        receivers = [row for row in roster_film if row["cells"][1].startswith("WR")]
        assert receivers and any("Catches/targets" in row["detail"] for row in receivers)
        for row in receivers:
            assert "Route preference ·" in row["detail"] and "Coach assignment ·" in row["detail"]
            assert row["detail"].count("Second read ·") <= 1
            throws = [p for p in played["events"] if str(p.get("targetID")) == row["key"]]
            deep = [p for p in throws if p["pass"]["targetAirYards"] >= 20]
            if throws:
                assert f'20+ air yd {sum(p["kind"] == "completion" for p in deep)}/{len(deep)}' in row["detail"]
        for position in ("OT", "OG", "C", "EDGE", "DT"):
            blocking = position in ("OT", "OG", "C")
            checked = 0
            for row in roster_film:
                if row["cells"][1].rstrip("0123456789") != position:
                    continue
                line = played["players"].get(row["key"], {})
                chart = line.get("film", {})
                sets = chart.get("passBlocks" if blocking else "rushOpportunities", 0)
                if not sets:
                    continue
                pressures = chart["pressuresAllowed"] if blocking else line["pressures"]
                subject = "pressure" if pressures == 1 else "pressures"
                if blocking:
                    subject += " allowed"
                assignment = ("block" if sets == 1 else "blocks") if blocking else ("rush" if sets == 1 else "rushes")
                sample = chart["blockingReference" if blocking else "rushingReference"]
                expected = sample["expectedHundredths"] / 100
                comparison = f"{expected:.1f} expected"
                if "rushPressureSample" in chart:
                    extra = chart["rushPressureSample"]["additionalAllowed" if blocking else "joined"]
                    first = pressures - extra
                    assert first == sample["pressures"], (position, row["key"], first, sample)
                    comparison = f"{first} first, {comparison}"
                summary = f"{pressures} {subject} on {sets} charted {assignment} · {comparison}"
                assert summary in row["detail"], (position, row["key"], summary, row["detail"])
                checked += 1
            assert checked > 0, position
        names = {p["id"]: p["name"] for team in saved_game["clubs"] for p in team["players"]}
        film_rows = {row["key"]: row for row in film["rows"]}
        for punt in (snap for snap in played["events"] if snap["kind"] == "punt"):
            chart = punt["puntChart"]
            row = film_rows[str(punt["id"])]
            kicking = saved_game["clubs"][punt["offenseID"]]["name"]
            receiving = saved_game["clubs"][chart["receivingClub"]]["name"]
            assert f"Score at kick: {kicking} {chart['kickingScore']} · {receiving} {chart['receivingScore']}" in row["snapChart"]
            if not punt["points"]:
                lost = chart.get("muff", {}).get("finish") == "coverage"
                if lost:
                    label = "Recovery spot" if chart.get("ending") else "Kicking team's ball"
                else:
                    label = "Receiving spot" if chart.get("ending") else "Receiving start"
                assert f"{label}: {kicking if lost else receiving} ·" in row["detail"]
            gunner = chart.get("bounce", {}).get("downedBy")
            if gunner is not None:
                assert f"Downed by: {names[gunner]}" in row["detail"] and "Returner:" not in row["detail"]
        route = next(a["option"] for a in film["actions"] if a["title"] == "Box score")
        for club in [user, played["awayID"] if played["homeID"] == user else played["homeID"]]:
            box = send("view", screen=route)
            assert box["screen"] == f"Box/{club}"
            totals = {r["key"]: r for r in box["rows"]}
            points = played["homePoints"] if played["homeID"] == club else played["awayPoints"]
            assert int(totals["stat-Points"]["cells"][1]) == points
            sacks = [str(p["id"]) for p in played["events"] if p["offenseID"] == club and p["kind"] == "sack"]
            assert int(totals["stat-Sacks taken"]["cells"][1]) == len(sacks)
            passers = [r for r in box["rows"] if r["cells"][2] == "QB"]
            def dropbacks(row):
                stats = played["players"][row["key"]]
                return stats["attempts"] + stats["sacksTaken"]
            starter = max(passers, key=dropbacks)
            jump = next(a for a in box["actions"] if a["title"] == "QB line · " + starter["cells"][0])
            assert jump["code"] == "focus" and jump["option"] == route and jump["focusKey"] == starter["key"]
            for passer in passers:
                line = played["players"][passer["key"]]
                calls = [p["pass"] for p in played["events"] if "pass" in p and str(p.get("passerID")) == passer["key"]]
                if calls:
                    groups = []
                    def charted(p):
                        # From #446 charts count a free rusher who forced the passer's hand. Tape filed between #242 and
                        # #446 counts the first rusher within reach before the play ends; older tape the first one free.
                        if p.get("forcedPressure") is not None:
                            return p["forcedPressure"]
                        near = p.get("proximity")
                        if near is None:
                            return p["pressured"]
                        end = p["pressureTime"] if p["result"] == "scrambled" and p["pressured"] else p["actionTime"]
                        return near["time"] <= end
                    for deep, label in ((True, "Downfield"), (False, "Short")):
                        reads = [p for p in calls if p["lookedDeep"] == deep]
                        if reads:
                            groups.append(f"{label} {sum(charted(p) for p in reads)}/{len(reads)}")
                    split = "Charted pressures by first read · " + " · ".join(groups)
                    assert split in passer["additionalStats"] and split not in passer["detail"]
                if line["attempts"] or line["sacksTaken"]:
                    word = "sack" if line["sacksTaken"] == 1 else "sacks"
                    assert f'{line["passTD"]} TD · {line["interceptions"]} INT · {line["sacksTaken"]} {word} taken' in passer["detail"]
                film_link = next((a for a in passer["actions"] if a["title"] == "Watch sacks taken"), None)
                assert bool(film_link) == (line["sacksTaken"] > 0)
                if film_link:
                    clips = send("view", screen=film_link["option"])
                    expected = [str(p["id"]) for p in played["events"] if p["kind"] == "sack" and str(p.get("passerID")) == passer["key"]]
                    assert [r["key"] for r in clips["rows"]] == expected
            if sacks:
                clips = send("view", screen=totals["stat-Sacks taken"]["actions"][0]["option"])
                assert [p["key"] for p in clips["rows"]] == sacks
                assert clips["columns"] == ["Time", "Quarterback", "Result", "Pressure"]
                assert all(("Pressure: " + p["cells"][3]) in p["detail"] for p in clips["rows"])
                assert all("Pressure: " in p["detail"] and "In coverage:" not in p["detail"] for p in clips["rows"])
                assert all(any(s.startswith("QB decision: ") for s in p["snapChart"]) for p in clips["rows"])
            reads = [p for p in played["events"] if p["offenseID"] == club and "secondRead" in p.get("pass", {})]
            if reads:
                total = totals["stat-QB progressions"]
                assert int(total["cells"][1]) == len(reads)
                clips = send("view", screen=total["actions"][0]["option"])
                assert clips["columns"] == ["Time", "First read", "Result", "Second read"]
                assert [p["key"] for p in clips["rows"]] == [str(p["id"]) for p in reads]
                for row, play in zip(clips["rows"], reads):
                    second = play["pass"]["secondRead"]
                    assert row["cells"][1] == names[play["firstReadID"]]
                    assert row["cells"][3] == names[second["receiverID"]]
                    if second["targeted"]:
                        assert second["receiverID"] == play["targetID"]
            chips = [p for p in played["events"] if p["offenseID"] == club and "pickup" in p.get("pass", {})]
            if chips:
                clips = send("view", screen=totals["stat-Extra blocker pickups"]["actions"][0]["option"])
                assert clips["columns"] == ["Time", "Extra blocker", "Result", "Pickup opponent"]
                assert len(clips["rows"]) == len(chips)
                for row, play in zip(clips["rows"], chips):
                    p = play["pass"]
                    blitz = p.get("blitz", {})
                    if blitz.get("helperPicksUp"):
                        opponent = blitz["rusherID"]
                        assert blitz["blockerID"] == p["pickup"]["playerID"]
                    else:
                        help_lane = p["pickup"].get("lane", "Edge")
                        if help_lane == "Edge" and p.get("farEdgeLed"):
                            # The far edge led his side. The help still went to the near edge.
                            opponent = p["oppositeEdge"]["rusherID"]
                        elif help_lane == "Interior" and p.get("secondInteriorLed"):
                            # The second tackle led the interior (#430). The help still went to the near guard's tackle.
                            opponent = p["oppositeInterior"]["rusherID"]
                        elif help_lane != p["rushLane"]:
                            opponent = p["otherRush"]["rusherID"]
                        elif blitz.get("arrivedFirst"):
                            opponent = blitz["displaced"]["rusherID"]
                        else:
                            opponent = play["rusherID"]
                    assert opponent in play["defensiveUnit"]
                    assert p["pickup"]["opponentID"] == opponent
                    assert row["cells"][1] == names[p["pickup"]["playerID"]]
                    assert row["cells"][3] == names[opponent]
            blocker = next(r for r in box["rows"] if r["cells"][2] in ("OT", "OG"))
            player_film = next(a["option"] for a in blocker["actions"] if a["title"] == "Watch player snaps")
            snaps = send("view", screen=player_film)
            assert len(snaps["rows"]) == played["players"][blocker["key"]]["snaps"]
            assert snaps["actions"][0]["option"] == route
            route = next(a["option"] for a in box["actions"] if a["title"].startswith("View "))
            assert box["actions"][0]["title"] == "Scoring plays"
        scoring = send("view", screen=film["actions"][0]["option"])
        events = [p for p in played["events"] if p["points"]]
        assert [r["key"] for r in scoring["rows"]] == [str(p["id"]) for p in reversed(events)]
        away_score, home_score = 0, 0
        for snap, row in zip(events, reversed(scoring["rows"])):
            if snap["scoringTeam"] == played["homeID"]:
                home_score += snap["points"]
            else:
                away_score += snap["points"]
            return_score = snap.get("defensiveTryReturn")
            if return_score:
                if return_score["clubID"] == played["homeID"]:
                    home_score += 2
                else:
                    away_score += 2
            assert row["cells"][-1] == f"{away_score}–{home_score}"
            headline_club = return_score["clubID"] if return_score and "Winning defensive two-point return" in row["detail"] else snap["scoringTeam"]
            assert row["cells"][1] == saved_game["clubs"][headline_club]["name"]
            watch = next(a for a in row["actions"] if a["title"] == "Watch this snap")
            assert watch["option"] == "Film" and watch["focusKey"] == row["key"]
        archived = send("view", screen="Archive")["rows"][0]
        film_route = archived["actions"][0]["option"]
        archived_page = send("view", screen=film_route)
        stored_film = archived_page["rows"]
        archived_scores = send("view", screen=archived_page["actions"][0]["option"])
        assert [r["cells"] for r in archived_scores["rows"]] == [r["cells"] for r in scoring["rows"]]
        clips = {r["key"] for r in stored_film}
        for row in archived_scores["rows"]:
            assert bool(row["actions"]) == (row["key"] in clips)

        book_route = next(a["option"] for a in archived_page["actions"] if a["title"] == "Box score")
        book = send("view", screen=book_route)
        assert next(r for r in book["rows"] if r["key"] == "Points")["cells"][1:] == [str(played["awayPoints"]), str(played["homePoints"])]
        away_book_route = next(a["option"] for a in book["actions"] if a["option"].endswith("/Away"))
        away_lines = send("view", screen=away_book_route)["rows"]
        for row in away_lines:
            pid = row["key"]
            assert int(row["card"]["grade"]) == played["players"][pid]["snaps"]
            assert row["detail"].splitlines()[0] == row["cells"][2]
            if row["cells"][1] in ("OT", "OG", "C"):
                sample = played["players"][pid].get("film", {}).get("sackProtection")
                if sample and sample["sets"]:
                    allowed = sample["sacksAllowed"]
                    assert row["cells"][2].startswith(f"{allowed} sack")
                    link = next((a for a in row["actions"] if a["title"] == "Watch sacks allowed"), None)
                    assert bool(link) == bool(allowed)
                    if link:
                        clips = send("view", screen=link["option"])
                        assert len(clips["rows"]) == allowed
            assert row["cells"][0] == names[int(pid)]
        assert any("Staff film" in row["cells"][2] for row in stored_film)
        fixture = send("view", screen="Schedule/1")["rows"][0]
        assert any(a.get("option") == film_route for a in fixture["actions"])
        stop()
        proc = launch()
        send("load", key=career)
        assert send("view", screen=film_route)["rows"] == stored_film
        assert send("view", screen=away_book_route)["rows"] == away_lines
        assert next(r for r in send("view", screen="Roster")["rows"] if r["key"] == qb)["cells"][1] == "QB1"
        restored_row = send("view", screen="Scouting")["rows"][0]
        assert restored_row["card"]["portrait"] == prospect["card"]["portrait"]
        restored = restored_row["scouting"]
        assert restored["pinned"] and ratings(restored) == final_ratings
        schedule = send("view", screen="Schedule/1")
        assert len(schedule["rows"]) == 16 and all("Final" in row["cells"][2] for row in schedule["rows"])
        choices = send("view", screen="Calendar")
        for option in ("injury", "trade"):
            choices = send("calendarPreference", screen="Calendar", key=option)
            assert next(row for row in choices["rows"] if row["key"] == option)["cells"][1] == "Off"
        paused = send("advanceCalendar", screen="Calendar", option="23")
        assert paused["title"] == "Week 9" and "deadline" in paused["rows"][0]["detail"]
        stop()
        proc = launch()
        reopened = send("load", key=career)
        assert reopened["rows"][0] == paused["rows"][0]
        assert next(row for row in send("view", screen="Calendar")["rows"] if row["key"] == "injury")["cells"][1] == "Off"
        playoffs = send("advanceCalendar", screen="Calendar", option="23")
        assert playoffs["title"] == "Wild card" and send("view", screen="Schedule/19")["rows"]
        assert send("seasonEnd")["phase"] == "Season review"
        completed = saved_career(save_path.read_bytes())
        featured = [game for game in completed["filmArchive"] if game["week"] > 18]
        rival_games = completed["otherPlayoffBooks"]
        assert len(featured) + len(rival_games) == 13
        game = rival_games[0]
        book = plistlib.loads(game["book"]["data"])
        passer = max(book["home"], key=lambda player: player["line"]["attempts"])
        club_file = "Club/" + str(game["home"])
        player_file = next(row for row in send("view", screen=club_file)["rows"] if row["key"] == str(passer["id"]))
        playoff_route = player_file["reports"]["playoffLog"] + "/from/" + club_file
        record = send("view", screen=playoff_route)
        assert record["rows"][0]["cells"][0] == "Career playoffs" and "Partial" not in record["subtitle"]
        game_key = str(completed["year"] * 1000 + game["fixture"])
        appearance = next(row for row in record["rows"] if row["key"] == game_key)
        passer_line = send("view", screen=appearance["actions"][0]["option"])
        assert passer_line["rows"][0]["cells"][0] == appearance["cells"][2]
        assert str(passer["line"]["passYards"]) in appearance["cells"][2]
        assert record["actions"][0]["option"] == club_file and record["actions"][0]["focusKey"] == str(passer["id"])
        archive = completed["playerHistory"]
        for role, count_key in [("progressions", "decisions"), ("secondRoutes", "reads"), ("secondCoverage", "reads")]:
            observed = {pid: line["film"]["assignments"][role] for pid, line in played["players"].items()
                        if role in line.get("film", {}).get("assignments", {})}
            assert observed, role
            for pid, first_week in observed.items():
                season_work = archive[pid][-1]["line"]["film"]["assignments"][role]
                assert season_work[count_key] >= first_week[count_key]
        standings = send("view", screen="Standings")
        leaders = send("view", screen=next(a["option"] for a in standings["actions"] if a["title"] == "League leaders"))
        assert leaders["rows"] and leaders["rows"][0]["cells"][1] == "1"
        leader = leaders["rows"][0]
        assert int(leader["cells"][2].replace(",", "")) == archive[leader["key"]][-1]["line"]["passYards"]
        stats = send("view", screen=next(a["option"] for a in leaders["actions"] if a["title"] == "Statistic"))
        pressure = next(row for row in stats["rows"] if row["cells"][0] == "Pressures")
        pressure = send("view", screen=pressure["actions"][0]["option"])
        assert pressure["rows"][0]["card"]["contextLabel"] == "Pressures"
        history = send("view", screen="History")
        assert len(history["rows"]) == 1 and history["rows"][0]["key"] == "2026"
        season = send("view", screen=history["rows"][0]["actions"][0]["option"])
        assert len([r for r in season["rows"] if r["key"].startswith("club-")]) == 32
        mvp = next(r for r in season["rows"] if r["key"] == "Most valuable player")
        assert mvp["cells"][1] == mvp["card"]["name"] and "2026 · Most valuable player" in mvp["careerNotes"]
        final = next(r for r in season["rows"] if r["key"] == "final")
        championship = send("view", screen=final["actions"][0]["option"])
        assert championship["rows"] and championship["actions"][0]["option"] == season["screen"]
        print("Season review reached", flush=True)
        page = send("retention")
        if not page.get("phase"):
            page = send("job", key=page["rows"][0]["key"])
        assert page["phase"] == "Retention"
        retention = send("view", screen="Roster")["rows"]
        # One club's roster can close a season with every player taking snaps, so read every club's file.
        league_files = retention + [row for club in range(32) for row in send("view", screen=f"Club/{club}")["rows"]]
        statuses = [n.splitlines()[2] for r in league_files for n in r.get("careerNotes", [])
                    if len(n.splitlines()) > 2 and n.splitlines()[2].endswith("No game snaps")]
        assert statuses and all("weekly check" in n or n.startswith(("Practice squad", "Injury on file")) for n in statuses), \
            "A closed season says what the league file confirms about a player's year without snaps."
        review_link = next(a for a in page["actions"] if a["title"] == "Review expiring contracts")
        review = send("view", screen=review_link["option"])
        expiring = {r["key"]: r for r in retention if r["cells"][-1] == "Expiring"}
        assert expiring and {r["key"] for r in review["rows"]} == expiring.keys()
        assert f"{len(expiring)} unsigned players" in review["subtitle"]
        workloads = [int(r["cells"][2].split()[0]) if r["cells"][2] != "No recorded snaps" else 0 for r in review["rows"]]
        assert workloads == sorted(workloads, reverse=True)
        for row in review["rows"]:
            assert row["actions"][0]["option"] == "Roster" and row["actions"][0]["code"] == "focus"
            assert row["card"]["portrait"] == expiring[row["key"]]["card"]["portrait"]
            dossier = expiring[row["key"]]
            terms, budget = row["franchiseTag"].splitlines()
            assert terms.startswith("Franchise tag · 1 year · $") and terms.endswith(" guaranteed")
            assert dossier["franchiseTag"] == row["franchiseTag"]
            tag = next((choice for choice in dossier["actions"] if choice["code"] == "tag"), None)
            assert bool(tag) == budget.endswith("signing room left")
            if tag:
                assert budget in tag["confirm"] and "before opening free agency" in tag["confirm"]
            else:
                assert budget.endswith(" short")
            assert f"Club extension estimate  ·  {row['cells'][3]} per year" in dossier["detail"]
            assert "Current contract  ·  0 yr" not in dossier["detail"]
            offer = next(a for a in dossier["actions"] if a["code"] == "extend")
            assert row["cells"][3] == "${:.2f}M".format(offer["annual"] / 1000)
        assert any("tag" in [a["code"] for a in r["actions"]] for r in retention)
        assert all(r["reports"]["development"][0] == "2026 season review" for r in retention if r["reports"].get("development"))
        assert any(any(note.startswith(("Improved ·", "Declined ·")) for note in r["reports"].get("development", [])) for r in retention)
        assert any("net avg" in r["detail"] for r in retention if r["cells"][1].startswith("P"))
        free_agency = send("freeAgency")
        assert free_agency["phase"] == "Free agency" and "2027" in free_agency["context"]
        agents = send("view", screen="Free agents")["rows"]
        assert expiring.keys() <= {r["key"] for r in agents}
        assert all(r["card"]["edition"] == "2027 free agency" for r in agents)
        targets = [r for r in reversed(agents) if r["cells"][1] == "WR"][:2]
        second, first = [r["key"] for r in targets]
        source = saves / (career + ".career")
        before_preview = source.read_bytes()
        forecast = send("previewTerms", screen="Free agents", key=second, annual=1250, years=2, guaranteed=1900, option="Back-loaded")
        assert [r["cells"][0:2] for r in forecast["rows"]] == [["2027", "$1,000,000"], ["2028", "$1,500,000"]]
        assert [r["cells"][3] for r in forecast["rows"]] == ["$900,000", "$0"]
        expensive = send("previewTerms", screen="Free agents", key=first, annual=250_000, years=1, guaranteed=0, option="Even")
        assert "2027" in expensive["subtitle"] and expensive["rows"][0]["cells"][2].startswith("Short $")
        assert forecast["offerCheck"]["canSubmit"] and "2027 cap charge $1,000,000" in forecast["offerCheck"]["summary"]
        assert not expensive["offerCheck"]["canSubmit"] and "short" in expensive["offerCheck"]["summary"]
        assert source.read_bytes() == before_preview
        send("offer", screen="Free agents", key=second, annual=1250, years=2, guaranteed=900, option="Back-loaded", fallback=True)
        page = send("offer", screen="Free agents", key=first, annual=4500, years=1, guaranteed=4500, option="Even")
        assert any(a["option"] == "Pending offers" for a in page["actions"] if a["code"] == "navigate")
        pending = send("view", screen="Pending offers")
        assert [r["key"] for r in pending["rows"]] == [second, first]
        editing = next(a for a in pending["rows"][0]["actions"] if a["code"] == "offer")
        assert (editing["annual"], editing["years"], editing["guaranteed"], editing["structure"], editing["fallback"]) == (1250, 2, 900, "Back-loaded", True)
        pending = send("prioritize", key=first, screen="Pending offers")
        assert [r["key"] for r in pending["rows"]] == [first, second]
        recap = send("resolve", screen="Pending offers")
        assert recap["screen"] == "Bidding results"
        assert [r["key"] for r in recap["rows"][:2]] == [first, second]
        assert "Signed with your club" in recap["rows"][0]["detail"]
        assert "Fallback withdrawn" in recap["rows"][1]["detail"]
        assert any("turned to " in r["detail"] for r in recap["rows"])
        stop()
        proc = launch()
        office = send("load", key=career)
        assert any(a.get("option") == "Bidding results" for a in office["actions"])
        assert send("view", screen="Bidding results")["rows"] == recap["rows"]
        owned = sum(r["cells"][0] == "Draft pick" and r["cells"][2].startswith(str(page["year"] + 1) + " round ")
                    for r in send("view", screen="Trade calls")["rows"])
        page = send("draft")
        incoming = next((a for a in page["actions"] if a.get("option") == "Draft pick offer"), None)
        # A club may call about the pick on the clock. Its offer page leads on to the same trade builder, and the
        # draft board stays the page the rest of the draft works from.
        offer = send("view", screen=incoming["option"]) if incoming else None
        if offer:
            assert {"acceptDraftClockBid", "declineDraftClockBid"}.issubset({a["code"] for a in offer["actions"]})
            assert offer["subtitle"].startswith("Give pick #")
        picker = next(a for a in (offer or page)["actions"] if a.get("option") == "Draft trade")
        partners = send("view", screen=picker["option"])
        assert len(partners["rows"]) == 31 and str(user) not in {r["key"] for r in partners["rows"]}
        slots = [int(r["cells"][1].split("#")[1]) for r in partners["rows"] if "#" in r["cells"][1]]
        assert slots == sorted(slots)
        selling = partners["subtitle"].removeprefix("Offering ")
        for partner in partners["rows"][:2]:
            offer = partner["actions"][0]
            opened = send(offer["code"], screen=partners["screen"], key=partner["key"], option=offer["option"])
            selected = [r for r in opened["rows"] if r["key"] == f"{user}/pick/{offer['option']}"]
            assert len(selected) == 1 and selected[0]["actions"][0]["code"] == "removeTradeAsset"
            next_pick, future = opened["rows"][:2]
            assert next_pick["key"].startswith(partner["key"] + "/pick/")
            assert partner["cells"][1].split("#")[1] == next_pick["cells"][0].split("#")[1].split()[0]
            assert future["key"].startswith(partner["key"] + "/pick/") and future["cells"][0].startswith(str(page["year"] + 2) + " R")
            assert future["actions"][0]["code"] == "addTradeAsset"
            assert selling in opened["subtitle"]
            # A proposal with an asset in it leads with the partner's answer to what would close it (#464).
            assert opened["actions"][0]["code"] == "tradeAsk"
            assert any(a["code"] == "navigate" and a.get("option") == "Draft trade" for a in opened["actions"])
        assert send("view", screen="Scouting")["subtitle"] == page["subtitle"]
        signed = {}
        while page["phase"] == "Draft":
            prospect = page["rows"][0]
            if not signed:
                prospect = next((r for r in page["rows"] if r["scouting"]["position"] == "QB"), prospect)
                alternate = next(role for role in prospect["scouting"]["roles"] if not role["teamRole"])
                filed_grade = f"{alternate['name']} {alternate['low']}–{alternate['high']}"
                filed = send("boardRole", screen="Scouting", key=prospect["key"], option=alternate["name"])
                assert filed["subtitle"] == page["subtitle"]
                stop()
                proc = launch()
                send("load", key=career)
                reopened = send("view", screen="Scouting")
                prospect = next(row for row in reopened["rows"] if row["key"] == prospect["key"])
                assert prospect["scouting"]["boardRole"] == alternate["name"]
                if prospect["scouting"]["position"] == "QB":
                    draft_outlook = send("projectPasser", key=prospect["key"])
            if "Final club pick" in page["subtitle"]:
                # Branch this test career to sell the final pick, then continue the drafted-player path.
                before_sale = save_path.read_bytes()
                choices = send("view", screen="Draft trade")["rows"]
                partner = choices[0]
                pick = partner["actions"][0]
                builder = send(pick["code"], screen="Draft trade", key=partner["key"], option=pick["option"])
                future = next(r for r in builder["rows"] if r["key"].startswith(partner["key"] + "/pick/")
                              and r["cells"][0].startswith(f"{page['year'] + 2} R7"))
                ask = send("addTradeAsset", screen=builder["screen"], key=future["key"])
                if not any(a["code"] == "completeProposal" for a in ask["actions"]):
                    add = next(r for r in ask["rows"] if r["key"].startswith(f"{user}/pick/")
                               and r["cells"][0].startswith(f"{page['year'] + 2} R6"))
                    ask = send("addTradeAsset", screen=builder["screen"], key=add["key"])
                assert any(a["code"] == "completeProposal" for a in ask["actions"])
                camp_office = send("completeProposal", screen=builder["screen"])
                assert (camp_office["phase"], camp_office["screen"]) == ("Training camp", "Office")
                stop()
                proc = launch()
                send("load", key=career)
                rights = {r["key"] for r in send("view", screen=builder["screen"])["rows"]}
                assert f"{user}/pick/{future['key'].split('/')[-1]}" in rights and future["key"] not in rights
                assert f"{user}/pick/{pick['option']}" not in rights
                save_path.write_bytes(before_sale)
                send("load", key=career)
            signed[prospect["key"]] = prospect["card"]
            page = send("pick", screen="Scouting", key=prospect["key"], rationale="Adds competition.",
                        openQuestion="Does the college assignment translate in camp?")
        assert len(signed) == owned and owned > 0 and page["phase"] == "Training camp"
        camp_pool = send("view", screen="Scouting")
        assert camp_pool["screen"] == "Undrafted rookies" and any(a.get("option") == "Draft tracker" for a in camp_pool["actions"])
        unsigned = camp_pool["rows"][0]
        assert unsigned["actions"][0]["code"] == "offer" and "careerNotes" in unsigned
        opening_offer = unsigned["actions"][0]
        assert (opening_offer["annual"], opening_offer["years"], opening_offer["fixedYears"]) == (750, 3, 3)
        assert 0 <= opening_offer["guaranteed"] <= 250 and "Rival clubs sign undrafted rookies before preseason game 1" in camp_pool["subtitle"]
        assert unsigned["cells"][2] == "Free agent" and unsigned["reports"]["draft"][0] == "Undrafted · " + unsigned["cells"][3]
        same_player = next(r for r in send("view", screen="Free agents")["rows"] if r["key"] == unsigned["key"])
        assert same_player["reports"]["draft"] == unsigned["reports"]["draft"]
        assert next(a for a in same_player["actions"] if a["code"] == "offer") == opening_offer
        rookies = [r for r in send("view", screen="Roster")["rows"] if r["key"] in signed]
        assert len(rookies) == len(signed)
        for row in rookies:
            college, pro = signed[row["key"]], row["card"]
            assert college["name"] == pro["name"] and college["affiliation"] != pro["affiliation"]
            assert identity(college["portrait"]) == identity(pro["portrait"])
            # A club knows its own players exactly from the day they join (#239), drafted rookies included.
            assert pro["gradeLabel"] == "Known OVR" and college["gradeLabel"] == "Overall estimate"
            assert pro["grade"] == row["cells"][2] and pro["grade"].isdigit()
            assert any(college["affiliation"] in note for note in row["reports"]["draft"])
            assert any("draft-night projection" in note for note in row["reports"]["draft"])
            if row["key"] == next(iter(signed)):
                assert any(filed_grade in note for note in row["reports"]["draft"])
            if row["key"] == next(iter(signed)) and college["position"] == "QB" and draft_outlook["rows"]:
                saved_outlook = next(note for note in row["reports"]["draft"] if "Draft-night passing outlook" in note)
                assert draft_outlook["rows"][1]["cells"][1] in saved_outlook
                throws, pressures = draft_outlook["rows"][-1]["cells"][1].split(" / ")
                assert f"{throws} second-read throws · {pressures} late pressures" in saved_outlook
            assert "Draft-day note · Adds competition." in row["reports"]["draft"]
            assert "Question from draft night · Does the college assignment translate in camp?" in row["reports"]["draft"]
        print(f"All {owned} draftees kept their faces from their college cards to the pro roster.", flush=True)
        send("preseason")
        projection = send("view", screen="Cutdown")
        assert projection["rows"] and any("on special teams" in r["detail"] for r in projection["rows"])
        worked = [r for r in projection["rows"] if " regular season · " in r["detail"] and r["cells"][2] != "Sign"]
        assert worked, "Incumbents show last season's dated workload at the cutdown."
        roster_keys = {r["key"] for r in send("view", screen="Roster")["rows"]}
        for row in worked:
            file_link = next(a for a in row["actions"] if a["title"] == "Player file")
            assert file_link["code"] == "focus" and file_link["option"] == "Roster" and row["key"] in roster_keys
        proposed_cut = next(r for r in projection["rows"] if r["cells"][2] == "Release")
        updated = send("protect", screen="Cutdown", key=proposed_cut["key"])
        assert any(r["key"] == proposed_cut["key"] and r["cells"][2] == "Protected" for r in updated["rows"])
        stop()
        proc = launch()
        send("load", key=career)
        def opening_roster(page):
            return {r["key"] for r in page["rows"] if r["cells"][2] != "Release"}
        final_plan = send("view", screen="Cutdown")
        displayed = opening_roster(final_plan)
        planned_ranges = {r["key"]: r["card"]["grade"] for r in final_plan["rows"] if r["key"] in displayed}
        # A free agent the plan signs shows the staff's range until he joins; then the club knows him exactly (#239).
        signings = {r["key"] for r in final_plan["rows"] if r["key"] in displayed and r["cells"][2] == "Sign"}
        assert len(displayed) == 53 and displayed == opening_roster(updated)
        send("camp")
        active = send("view", screen="Roster")["rows"]
        assert {r["key"] for r in active} == displayed
        assert {r["key"]: r["card"]["grade"] for r in active if r["key"] not in signings} == \
            {key: grade for key, grade in planned_ranges.items() if key not in signings}
        for row in (r for r in active if r["key"] in signings):
            assert row["card"]["gradeLabel"] == "Known OVR" and row["card"]["grade"].isdigit(), row["card"]
        page = send("next")
        year = page["year"]
        assert year == 2027 and page["title"] == "Week 1"
        archive = saved_career(save_path.read_bytes())["draftArchive"][unsigned["key"]]
        assert "draftSlot" not in archive and "teamID" not in archive and archive["collegeClassYear"] == year
        assert archive["school"] == unsigned["cells"][3]
        roster = send("view", screen="Roster")["rows"]
        assert any(r["key"] in signed for r in roster)
        stop()
        proc = launch()
        assert send("shelf")["rows"][0]["key"] == career
        page = send("load", key=career)
        assert page["year"] == year and page["title"] == "Week 1" and page["careerID"] == career
        assert page.get("notice") is None
        reopened = saved_career(save_path.read_bytes())
        rival_file = send("view", screen=f"Club/{rival}")
        assert check_rival_receiving_history(rival_file["rows"], reopened["playerHistory"], reopened["clubs"]) > 0
        prior = reopened["market"]["lastSeason"]
        assert check_skill_production(send("view", screen="Roster")["rows"], prior, year - 1) > 0
        reopened_roster = send("view", screen="Roster")["rows"]
        assert check_corner_profiles(reopened_roster, prior, year - 1) > 0
        assert check_linebacker_and_safety_profiles(reopened_roster, prior, year - 1,
                                                   preseason=reopened["preseasonStatistics"], preseason_year=year) > 0
        check_skill_production(send("view", screen="Free agents")["rows"], prior, year - 1)
        assert send("view", screen=playoff_route)["rows"] == record["rows"]
        assert [(r["key"], r["card"]) for r in send("view", screen="Roster")["rows"]] == [(r["key"], r["card"]) for r in roster]
        duplicate = subprocess.run([engine], input='{"action":"shelf"}\n', capture_output=True,
                                   encoding="utf-8", env=env, check=True, timeout=30)
        assert "busy" in json.loads(duplicate.stdout)["error"]
        stop()
        (saves / (career + ".career")).write_bytes(b"interrupted file")
        proc = launch()
        recovered = send("load", key=career)
        assert recovered["careerID"] == career and recovered["phase"] == "Training camp"
        assert "previous save" in recovered["notice"] and "Training camp" in recovered["notice"]
        standings = send("view", screen="Standings")
        gm = send("view", screen=next(a["option"] for a in standings["actions"] if a["title"] == "GM career"))
        assert next(a for a in gm["actions"] if a["code"] == "retire")["confirm"]
        retired = send("retire", screen=gm["screen"])
        assert retired["phase"] == "Retired" and any("Retired as GM" in r["detail"] for r in retired["rows"])
        assert retired["columns"][2] == "Regular season" and retired["rows"][0]["cells"][2] == gm["rows"][0]["cells"][2]
        history = send("view", screen="History")
        directory_route = next(a["option"] for a in history["actions"] if a["title"] == "Retired players")
        directory = send("view", screen=directory_route)
        ordinary = next(r for r in directory["rows"] if r["cells"][0] != mvp["cells"][1])
        assert "card" not in ordinary and len(ordinary["cells"]) == 4
        player_route = ordinary["actions"][0]["option"]
        player_file = send("view", screen=player_route)["rows"][0]
        assert player_file["card"]["name"] == ordinary["cells"][0] and "Last filed grade" == player_file["card"]["gradeLabel"]
        saved = save_path.read_bytes()
        shelf = send("shelf")
        assert shelf["rows"][0]["actions"][0]["title"] == "Open career archive"
        stop()
        proc = launch()
        assert send("load", key=career)["rows"] == retired["rows"]
        assert send("view", screen="Roster")["screen"] == "GM career"
        assert send("view", screen=player_route)["rows"][0] == player_file
        post_archive = send("view", screen=playoff_route)
        assert post_archive["rows"] == record["rows"] and post_archive["phase"] == "Retired"
        assert post_archive["actions"][0]["code"] == "navigate" and post_archive["actions"][0]["focusKey"] == str(passer["id"])
        for route in ["History", directory_route, player_route, "History/2026", "Leaders/career/pressures", film_route, away_book_route, f"Club/{user}"]:
            archive_page = send("view", screen=route)
            assert archive_page["rows"] and archive_page["phase"] == "Retired"
            assert all(a["code"] == "navigate" for row in [archive_page] + archive_page["rows"] for a in row.get("actions", []))
        for action in ["week", "pin", "retire"]:
            proc.stdin.write(json.dumps({"action": action, "key": prospect["key"]}) + "\n")
            proc.stdin.flush()
            assert "read-only" in json.loads(proc.stdout.readline())["error"]
        assert save_path.read_bytes() == saved
        test_role_confidence(send)
        test_free_agent_grades_after_hiring_a_scout(send)
        test_spring_offer_describes_the_coachs_actual_opening(send)
        test_injury_return(send, saves)
        stop()
        print("All owned picks, camp cutdown, year two, retirement and the read-only archive passed.", flush=True)
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as saves:
        engine = Path(sys.argv[1]).resolve()
        hiring = Path(__file__).resolve().parents[1] / "Tools/Experiments/FirstAppointment/play_hiring_week.py"
        runpy.run_path(str(hiring))["play"](engine, Path(saves) / "first-appointment", 826529, True)
        test(engine, Path(saves))
        runpy.run_path(str(Path(__file__).with_name("test-offer-answers.py")))["test"](engine, Path(saves) / "offer-answers")
