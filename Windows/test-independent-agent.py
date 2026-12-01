"""Check whether changing the buyer's scout changes an agent's answer to identical terms.

Run python -B Windows/test-independent-agent.py path/to/PersonnelEngine.exe.
Use --source-engine to reuse the original league's opening market on a later build.
"""
import argparse
import json
from pathlib import Path
import runpy
import shutil
from tempfile import TemporaryDirectory


engine = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))["engine"]


def opening_market(executable, saves):
    saves.mkdir()
    with engine(executable, saves) as send:
        page = send("new", seed=19674)
        career = saves / (page["careerID"] + ".career")
        send("job", key="20")
        send("seasonEnd")
        send("retention")
        send("freeAgency")
    return career


def resolve_offer(executable, saved, folder, player, annual, hire):
    folder.mkdir()
    checkpoint = folder / saved.name
    shutil.copyfile(saved, checkpoint)
    with engine(executable, folder) as send:
        send("load", key=checkpoint.stem)
        if hire:
            send("hire", key="246", option="Scouting director", screen="Staff")
    with engine(executable, folder) as send:
        send("load", key=checkpoint.stem)
        card = next(r for r in send("view", screen="Free agents")["rows"] if r["key"] == str(player))
        terms = dict(key=str(player), screen="Free agents", annual=annual, years=2, guaranteed=annual, option="Even")
        assert send("previewTerms", **terms)["offerCheck"]["canSubmit"]
        send("offer", **terms)
        send("resolve")
        send("load", key=checkpoint.stem)
        result = next(r for r in send("view", screen="Bidding results")["rows"] if r["key"] == str(player))
        return card["cells"], result["cells"], result["detail"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("--source-engine", type=Path)
    args = parser.parse_args()
    with TemporaryDirectory() as temp:
        folder = Path(temp)
        saved = opening_market(args.source_engine or args.engine, folder / "spring")
        for player, annual in [(1002, 2350), (2502, 4250)]:
            old, new = [resolve_offer(args.engine, saved, folder / f"{player}-{hire}", player, annual, hire)
                        for hire in (False, True)]
            assert old[0][4] != new[0][4], "This comparison needs directors with different price estimates."
            assert old[0][3] == new[0][3], "The projected job must stay the same."
            assert old[1:] == new[1:], f"The agent changed the decision for {old[0][0]}."
            print(json.dumps({"player": old[0][0], "priceWithOldScout": old[0][4],
                              "priceWithNewScout": new[0][4], "decision": old[1][2]}, ensure_ascii=False))


if __name__ == "__main__":
    main()
