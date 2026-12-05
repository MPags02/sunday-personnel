import pathlib
import sys

file = pathlib.Path(sys.argv[1])
source = file.read_text()
anchor = "            if week <= 18 { game.fileSchemeFilm(home: home.team.plan, away: away.team.plan) }\n"
assert source.count(anchor) == 1, "Regular-season gamebook hook moved"
updated = anchor + "            if week <= 18 { RecordVolumeAudit.record(game) }\n"
file.write_text(source.replace(anchor, updated))
