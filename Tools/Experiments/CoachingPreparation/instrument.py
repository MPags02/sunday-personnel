from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
marker = "            if week <= 18 { game.fileSchemeFilm(home: home.team.plan, away: away.team.plan) }"
if source.count(marker) != 1:
    raise RuntimeError("Expected one career game recorder before scheme film")
observer = """            CoachingReplay.record(game, fixture: fixture, home: home.team.plan, away: away.team.plan,
                                  homeDelegates: staffMember(.head, club: fixture.home)?.callsOffense == false,
                                  awayDelegates: staffMember(.head, club: fixture.away)?.callsOffense == false)
"""
path.write_text(source.replace(marker, observer + marker, 1))
