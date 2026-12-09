"""Compare both exact player-summary implementations on the same Swift fixture."""
from pathlib import Path
import subprocess
import sys

base, output = sys.argv[1:]
root = Path.cwd()


def types_and_readers(revision: str | None, owner: str):
    def app_file(filename):
        path = "App/" + filename
        if revision:
            return subprocess.check_output(["git", "show", f"{revision}:{path}"], text=True)
        return (root / path).read_text()

    almanac = app_file("AlmanacPieces.swift")
    wire = app_file("LeagueFeedRoom.swift")
    a = almanac[almanac.index("struct AlmanacPeople {"):almanac.index("    func activePlayers(in")]
    w = wire[wire.index("struct WireName {"):wire.index("/// Consecutive rows under one heading.")]
    types_a, methods_a = a.split("extension LeagueHistoryReader {\n", 1)
    types_w, methods_w = w.split("extension LeagueHistoryReader {\n", 1)
    return types_a + types_w, (
        f"actor {owner} {{}}\n\nextension {owner} {{\n{methods_a}}}\n\n"
        f"extension {owner} {{\n{methods_w}"
    )


types, before = types_and_readers(base, "ReleasedWireReader")
types_new, after = types_and_readers(None, "UpdatedWireReader")
assert types == types_new
driver = (root / "Tools/Experiments/WirePeople/measure.swift").read_text()
Path(output).write_text("import Foundation\n\n" + types + before + after + driver)
