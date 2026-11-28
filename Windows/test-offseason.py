"""Exercise the shipped Windows engine in an isolated career directory."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def test(engine, saves):
    env = dict(os.environ, SUNDAY_PERSONNEL_SAVES=str(saves), PATH=os.environ["SystemRoot"] + r"\System32")

    def launch():
        return subprocess.Popen([engine], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                text=True, encoding="utf-8", env=env)

    def send(action, **params):
        proc.stdin.write(json.dumps(dict(action=action, **params)) + "\n")
        proc.stdin.flush()
        page = json.loads(proc.stdout.readline())
        assert "error" not in page, (action, page)
        return page

    def stop():
        proc.stdin.close()
        assert proc.wait(timeout=30) == 0

    proc = launch()
    try:
        assert not send("shelf")["rows"]
        page = send("new", seed=31)
        career = page["careerID"]
        page = send("job", key=page["rows"][0]["key"])
        assert page["phase"] == "Season"
        assert send("view", screen="Staff")["rows"][0]["cells"][2] == "Your club"
        assert any(row["cells"][0] == "Draft pick" for row in send("view", screen="Trade calls")["rows"])
        assert send("view", screen="Reserves")["screen"] == "Reserves"
        qbs = [r for r in send("view", screen="Roster")["rows"] if r["cells"][1].startswith("QB")]
        qb = qbs[1]["key"]
        page = send("raise", screen="Roster", key=qb)
        assert next(r for r in page["rows"] if r["key"] == qb)["cells"][1] == "QB1"
        prospect = send("view", screen="Scouting")["rows"][0]
        card = prospect["scouting"]
        scheme = next(r for r in card["roles"] if r["teamRole"])
        assert prospect["cells"][3] == f"{scheme['low']}–{scheme['high']}"
        page = send("film", screen="Scouting", key=prospect["key"], option=next(a["option"] for a in prospect["actions"] if a["code"] == "film"))
        assert "2 scouting visits" in page["subtitle"]
        scouted = next(r["scouting"] for r in page["rows"] if r["key"] == prospect["key"])
        assert len(scouted["visits"]) == 1 and scouted["visits"][0]["finding"]
        send("pin", screen="Scouting", key=prospect["key"])
        send("week")
        assert len(send("view", screen="Film")["rows"]) > 30
        stop()
        proc = launch()
        send("load", key=career)
        assert next(r for r in send("view", screen="Roster")["rows"] if r["key"] == qb)["cells"][1] == "QB1"
        assert send("view", screen="Scouting")["rows"][0]["scouting"]["pinned"]
        assert send("seasonEnd")["phase"] == "Season review"
        print("Season review reached", flush=True)
        page = send("retention")
        if not page.get("phase"):
            page = send("job", key=page["rows"][0]["key"])
        assert page["phase"] == "Retention"
        assert any("tag" in [a["code"] for a in r["actions"]] for r in send("view", screen="Roster")["rows"])
        assert send("freeAgency")["phase"] == "Free agency"
        player = next(r for r in reversed(send("view", screen="Free agents")["rows"]) if r["actions"])
        page = send("offer", screen="Free agents", key=player["key"], annual=900, years=1, guaranteed=750, option="Even")
        assert any("Your offer" in r["detail"] for r in page["rows"])
        send("resolve")
        page = send("draft")
        signed = []
        while page["phase"] == "Draft":
            prospect = page["rows"][0]
            signed.append(prospect["key"])
            page = send("pick", screen="Scouting", key=prospect["key"])
        assert len(signed) == 7 and page["phase"] == "Training camp"
        send("preseason")
        send("camp")
        assert len(send("view", screen="Roster")["rows"]) == 53
        page = send("next")
        year = page["year"]
        assert year == 2027 and page["title"] == "Week 1"
        roster = send("view", screen="Roster")["rows"]
        assert any(r["key"] in signed for r in roster)
        stop()
        proc = launch()
        assert send("shelf")["rows"][0]["key"] == career
        page = send("load", key=career)
        assert page["year"] == year and page["title"] == "Week 1" and page["careerID"] == career
        assert [r["key"] for r in send("view", screen="Roster")["rows"]] == [r["key"] for r in roster]
        duplicate = subprocess.run([engine], input='{"action":"shelf"}\n', capture_output=True,
                                   encoding="utf-8", env=env, check=True, timeout=30)
        assert "busy" in json.loads(duplicate.stdout)["error"]
        stop()
        (saves / (career + ".career")).write_bytes(b"interrupted file")
        proc = launch()
        recovered = send("load", key=career)
        assert recovered["careerID"] == career and recovered["phase"] == "Training camp"
        stop()
        print("Seven picks, camp cutdown, year two and exact roster reload passed.", flush=True)
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as saves:
        test(Path(sys.argv[1]).resolve(), Path(saves))
