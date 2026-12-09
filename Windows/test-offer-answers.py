"""Make free agent offers in season and read the agent's answers (#468).

python Windows/test-offer-answers.py path/to/PersonnelEngine.exe
"""
from pathlib import Path
import runpy
import sys
import tempfile

engine = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))["engine"]


def low_offer(send, row):
    """Offer the minimum for one year, with a release when the roster is full."""
    options = send("releaseOptions", key=row["key"])["rows"]
    exits = [r for r in options if r["key"]]
    terms = dict(screen="Free agents", key=row["key"], annual=750, years=1, guaranteed=0, option="Even")
    for release in [None] + [int(r["key"]) for r in exits]:
        fields = dict(terms, **({"releasing": release} if release else {}))
        if send("previewTerms", **fields)["offerCheck"]["canSubmit"]:
            send("offer", **fields)
            return True
    return False


def estimate(row):
    """The club's own yearly estimate for a free agent, in dollars, from the market table."""
    return float(row["cells"][4].strip("$M")) if row["cells"][4].endswith("M") else 0.0


def check_answer(row, name):
    verdict = row["cells"][2].split(" · ")[0]
    assert verdict in ("Yes", "No", "Not yet", "Not sent"), row["cells"]
    lines = row["detail"].splitlines()
    assert lines[0].startswith("Your offer · ") and ("$0.75M per year" in lines[0] or "$750,000/yr" in lines[0]), lines[0]
    assert lines[1].startswith(verdict + " · Week "), lines[1]
    assert row["cells"][0].startswith(name), row["cells"]
    if row["cells"][2].startswith(("No · Agent countered", "No · Player declined")):
        assert any(line.startswith("His ask is $") and "short." in line for line in lines), lines
        assert any(line.startswith("Total · $") for line in lines) and any(line.startswith("Short by · $") for line in lines), lines
    if "--show" in sys.argv:
        print(row["cells"], *lines, sep="\n", flush=True)
    return verdict


def test(executable, saves):
    saves.mkdir(parents=True, exist_ok=True)
    with engine(executable, saves) as send:
        openings = send("new", seed=64511)["rows"]
        office = send("job", key=openings[0]["key"])
        assert not any(a.get("option") == "Offer answers" for a in office["actions"])
        assert send("view", screen="Offer answers")["rows"] == []
        # Asks fall toward the minimum through the season, so look for the refusal: each week, offer the minimum
        # to the free agents the club prices highest until one of them says no.
        verdicts, asked = [], set()
        for _ in range(6):
            market = [row for row in send("view", screen="Free agents")["rows"] if row["key"] not in asked]
            market.sort(key=estimate, reverse=True)
            sent = [row for row in market[:8] if low_offer(send, row)][:3]
            assert sent, "the sample needs a free agent the club can make an offer to"
            asked.update(row["key"] for row in sent)
            office = send("week", screen="Office")
            link = next(a for a in office["actions"] if a.get("option") == "Offer answers")
            assert link["title"].startswith("Offer answers · "), link
            answers = {row["key"]: row for row in send("view", screen="Offer answers")["rows"]}
            verdicts += [check_answer(answers[row["key"]], row["cells"][0].split(" · ")[0]) for row in sent]
            if "No" in verdicts:
                break
        assert "No" in verdicts, "the sample needs a refused offer"
        assert send("view", screen="Pending offers")["rows"] == []

        # Asking for the answer from the pending list opens the answers.
        market = send("view", screen="Free agents")["rows"]
        again = next(row for row in market if low_offer(send, row))
        pending = send("view", screen="Pending offers")
        assert any(a["code"] == "resolve" and a["title"] == "Get answers now" for a in pending["actions"])
        page = send("resolve", screen="Pending offers")
        assert page["screen"] == "Offer answers", page["screen"]
        check_answer(next(r for r in page["rows"] if r["key"] == again["key"]), again["cells"][0].split(" · ")[0])
    print("In-season offers were answered with a verdict and the agent's figures.", flush=True)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        test(Path(sys.argv[1]).resolve(), Path(folder) / "offer-answers")
