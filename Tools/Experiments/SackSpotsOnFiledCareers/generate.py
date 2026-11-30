"""Build a same-snap replay against the saved career's unmodified PersonnelCore library."""
from pathlib import Path
import sys

here = Path(__file__).resolve().parent
football = here.parents[2] / "Sources/PersonnelCore/Football"
source = (football / "PassPlay.swift").read_text(encoding="utf8")
peer = source[source.index("public enum Passing {"):].replace("public enum Passing {", "enum SpotPassing {", 1)
edits = {"play.secondRead?.targeted = secondTarget != nil": "",
         "play.sackSpot = spot": "if let spot { observeSpot(spot) }",
         "onTackle: (Int) -> Void) -> PassEvidence {":
             "onTackle: (Int) -> Void, observeSpot: (SackSpot) -> Void = { _ in }) -> PassEvidence {"}
for before, after in edits.items():
    if peer.count(before) != 1:
        raise ValueError(before)
    peer = peer.replace(before, after)
types = (football / "SackSpot.swift").read_text(encoding="utf8")
main = (here / "replay.swift.txt").read_text(encoding="utf8")
Path(sys.argv[1]).write_text(main.replace("// MATCHED_RESOLVER", types + "\n" + peer), encoding="utf8")
