"""Reopen or keep playing an ordinary career and verify a clean QB run on three Windows screens."""

import argparse
import json
from pathlib import Path
import shutil
from uuid import UUID

from saved import engine, observe_film, read_career


def inspect(executable, source, directory, advance, passer):
    directory.mkdir(parents=True, exist_ok=True)
    state = read_career(source, include_history=False)
    key = str(UUID(state["id"])).upper()
    file = directory / (key+".career")
    if file.exists():
        raise FileExistsError(f"Verification would overwrite {file}")
    shutil.copyfile(source,file)
    with engine(executable,directory) as send:
        send("load",key=key)
        for step in range(19-state["week"] if advance else 1):
            if advance:
                send("week")
            live = read_career(file,include_history=False)
            game = live["latestGame"]
            fixture = game["playedFixture"]["scheduled"]
            if advance and fixture["week"] != state["week"]+step:
                continue
            for play in game["events"]:
                chart = play.get("pass",{})
                if chart.get("cleanPocketRunDepth") is None or (passer is not None and play.get("passerID") != passer):
                    continue
                assert chart["result"]=="scrambled" and not chart["pressured"] and chart["secondRead"]["open"] is False
                assert play["carrierID"]==play["passerID"] and play.get("defenderID") is None
                send("load",key=key)
                rows = observe_film(send,play,play["offenseID"])
                for row in rows:
                    assert row["cells"][2].startswith("Clean-pocket scramble")
                    assert any(f.startswith("Escape lane:") and "yd deep" in f for f in row["chart"])
                    assert not any(f.startswith("Pressure:") for f in row["detail"].splitlines())
                return {"week":fixture["week"],"fixture":fixture["fixture"],"snap":play["id"],"quarterback":play["passerID"],
                        "down":play["down"],"toGo":play["toGo"],"spot":play["spot"],"yards":play["yards"],"rows":rows}
    raise ValueError("This saved period contained no qualifying clean-pocket scramble")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("executable","save","directory","output"):
        parser.add_argument(name,type=Path)
    parser.add_argument("--next", action="store_true")
    parser.add_argument("--qb",type=int)
    a=parser.parse_args()
    a.output.write_text(json.dumps(inspect(a.executable,a.save,a.directory,a.next,a.qb),indent=2))
