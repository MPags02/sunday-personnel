"""Attach the pinned career observer and double-check gamebook pass accounting."""

from pathlib import Path
import sys


def insert_once(path, anchor, lines):
    source = path.read_text()
    if source.count(anchor) != 1:
        raise ValueError(f"Expected one observation point in {path.name}")
    path.write_text(source.replace(anchor, anchor + "\n" + lines, 1))


def main(career, observer):
    insert_once(
        Path(career),
        "            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)",
        "            if week <= 18 { RushingCareerAudit.record(game, home: home.team, away: away.team) }",
    )
    insert_once(
        Path(observer),
        "    static func record(_ game: GameRecord, home: GameClub, away: GameClub) {",
        """        var snaps = 0, sacks = 0
        for play in game.events where play.passerID != nil {
            switch play.kind {
            case .completion, .incompletion, .interception: snaps += 1
            case .sack: sacks += 1
            default: break
            }
        }
        precondition(snaps == game.players.values.reduce(0) { $0 + $1.attempts },
                     "Pass attempts don't match the gamebook for \\(home.id) vs \\(away.id)")
        precondition(sacks == game.players.values.reduce(0) { $0 + $1.sacksTaken },
                     "Sacks don't match the gamebook for \\(home.id) vs \\(away.id)")""",
    )


if __name__ == "__main__":
    main(*sys.argv[1:])
