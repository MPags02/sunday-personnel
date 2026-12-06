from pathlib import Path
import sys


def replace_once(path, original, replacement):
    source = path.read_text()
    assert source.count(original) == 1, (path, original)
    path.write_text(source.replace(original, replacement))


sources = Path(sys.argv[1])
kicking = sources / "Football" / "Placekicking.swift"
game = sources / "Football" / "FootballGame.swift"
career = sources / "League" / "Career.swift"

replace_once(kicking, """staff: StaffPlan, draw: Double) -> FourthDownUnit? {""",
             """staff: StaffPlan, draw: Double, rewardReliableKick: Bool = true) -> FourthDownUnit? {""")
replace_once(kicking, """        if quarter < 4 || scoreMargin >= -3 {
            // A high-percentage field goal""",
             """        if rewardReliableKick && (quarter < 4 || scoreMargin >= -3) {
            // A high-percentage field goal""")

replace_once(game, """        } else if !kneel && (endOfHalfKick || kick || readyToKick) {
            let protection""",
             """        } else if !kneel && (endOfHalfKick || kick || readyToKick) {
            if RecordVolumeAudit.collectChoices && kick && !endOfHalfKick && !readyToKick
                && firstOfTwo == nil && longFourth == .kick {
                let alternative = placekicking.longFourthDown(spot: spot, toGo: distance,
                    quarter: quarter, seconds: seconds, scoreMargin: margin, timeouts: timeouts[side],
                    offense: attackers, defense: defenders, staff: strength, draw: draw, rewardReliableKick: false)
                precondition(alternative == .kick || alternative == .offense,
                             "Removing the comparison premium only allows more fourth-down tries")
                RecordVolumeAudit.recordChoice(club: attackers.club.id, kickDistance: kickDistance,
                                               switchToOffense: alternative == .offense)
            }
            let protection""")

replace_once(career, """            var match = try FootballGame(home: home.team, away: away.team,""",
             """            RecordVolumeAudit.collectChoices = week <= 18
            var match = try FootballGame(home: home.team, away: away.team,""")
replace_once(career, """            var game = match.finish()
            if week <= 18""",
             """            var game = match.finish()
            RecordVolumeAudit.collectChoices = false
            if week <= 18""")
