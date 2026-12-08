"""Add counters to a scratch copy of the replacement reader."""

from pathlib import Path
import sys

file = Path(sys.argv[1])
source = file.read_text()
entry = "func rivalReplacementSearches(in ledger: LeagueMarket, priority: [Athlete], user: Int?) throws -> [RivalMarketSearch] {\n"
read = "            (player.id, proScoutingFilm(for: player))\n"
assert source.count(entry) == 1 and source.count(read) == 1
source = source.replace(entry, entry + """        ReplacementFilmProbe.calls += 1
        let searchStarted = DispatchTime.now().uptimeNanoseconds
        defer { ReplacementFilmProbe.nanoseconds += DispatchTime.now().uptimeNanoseconds - searchStarted }
""").replace(read, """            ReplacementFilmProbe.reads += 1
            return (player.id, proScoutingFilm(for: player))
""")
file.write_text(source)
