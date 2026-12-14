"""Keep the exact old and new recap functions available in hosted scratch."""
from pathlib import Path
import sys

league, old_file, driver = map(Path, sys.argv[1:])
almanac = league / "Almanac.swift"
stats = league / "SeasonStatTable.swift"
old = old_file.read_text()
signature = ("    func clubStatLeaders(club: Int, year season: Int,\n"
             "                         checkingCancellation: () throws -> Void) rethrows -> [ClubStatLeader] {")
assert old.count(signature) == 1 and old.endswith("    }\n}\n")
baseline = old[old.index(signature):-2].replace("func clubStatLeaders(", "func originalClubStatLeaders(", 1)
almanac.write_text(almanac.read_text() + "\nextension Career {\n" + baseline + "}\n")
stats_source = stats.read_text()
anchor = "rethrows -> (rows: [SeasonStatRow], games: Int) {\n"
assert stats_source.count(anchor) == 1
stats.write_text(stats_source.replace(anchor, anchor + "        AlmanacLeaderProbe.scanStarted()\n"))
source = driver.read_text()
anchor = 'case "compare":\n'
assert source.count(anchor) == 1
splice = '''case "recap-leader-scan":
    precondition(arguments.count == 4)
    let saved = try load(arguments[2])
    try AlmanacLeaderProbe.run(saved, age: Int(arguments[3])!)

'''
driver.write_text(source.replace(anchor, splice + anchor))
