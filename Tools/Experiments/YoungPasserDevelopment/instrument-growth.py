"""Insert only fixture observation into a scratch copy of the released career."""
from pathlib import Path
import sys

career = Path(sys.argv[1])
source = career.read_text()
kickoff = """            var match = try FootballGame(home: home.team, away: away.team, seed: random.next(),
                                         playoff: week > 18, roof: StadiumRoof.of(club: fixture.home))
"""
captured = """            let fixtureSeed = random.next()
            let roof = StadiumRoof.of(club: fixture.home)
            var match = try FootballGame(home: home.team, away: away.team, seed: fixtureSeed,
                                         playoff: week > 18, roof: roof)
"""
recorded = "            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)\n"
observer = """            if week <= 18 {
                PasserFilmAudit.record(game)
                try GrowthReplay.observe(game, home: home.team, away: away.team, seed: fixtureSeed,
                                         roof: roof, fixture: fixture.id, week: week)
            }
"""
assert source.count(kickoff) == 1 and source.count(recorded) == 1
career.write_text(source.replace(kickoff, captured).replace(recorded, recorded + observer))
