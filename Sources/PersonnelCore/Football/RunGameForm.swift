import Foundation

/// Designed carries and their yards: what a staff has seen its running game do (#474).
struct RunForm: Codable, Equatable {
    var carries = 0, yards = 0

    mutating func record(_ gain: Int) {
        carries += 1
        yards += gain
    }

    /// Yards per carry above a league carry, shrunk toward it by `phantom` ordinary carries.
    func edge(phantom: Double) -> Double {
        (Double(yards) + RunGameForm.leagueYardsPerCarry * phantom) / (Double(carries) + phantom) - RunGameForm.leagueYardsPerCarry
    }
}

/// How NFL staffs answer a running game by its results. nflverse play-by-play 2021-24, regular season, designed runs
/// (scrambles, kneels and two-point tries left out); scripts in lanes/474.
enum RunGameForm {
    static let leagueYardsPerCarry = 4.3

    /// On first and second down in the first three quarters of a one-score game, outside the last two minutes of the half,
    /// each yard per carry the run game has gained so far in the game, above or below a league carry and shrunk by six
    /// ordinary carries, moved the call away from or toward the pass by 0.089 on the log-odds scale (logit of dropback on
    /// down-and-distance and the club's own pass rate in its other games). A season's earlier run results did not move
    /// its later calls (coefficient 0.02, standard error 0.03), so only the game in hand counts. A more adaptable
    /// coordinator answers more; an average one answers as the league does.
    static func passLean(_ form: RunForm, adaptation: Double?) -> Double {
        guard form.carries > 0 else { return 0 }
        return -0.089 * form.edge(phantom: 6) * (0.5 + (adaptation ?? 0.5))
    }

    /// Between games, a back's share of the top two backs' carries rose by 0.275 on the log-odds scale for each yard per
    /// carry he had gained to date beyond the other back, each average shrunk by twenty ordinary carries, after his share
    /// to date. Within a game his share did not follow his first-half carries. The staff weighs the backs' work for this
    /// club this season when it chooses the back for a series. A series choice moves only part of a game's carries (the
    /// opening series and tired backs follow other rules), so the weight on it is set so that the same measure over
    /// engine careers lands near the NFL's 0.275.
    static let seriesShareWeight = 1.0

    static func seriesShare(_ share: Double, lead: RunForm?, relief: RunForm?) -> Double {
        guard lead != nil || relief != nil else { return share }
        let gap = (relief ?? RunForm()).edge(phantom: 20) - (lead ?? RunForm()).edge(phantom: 20)
        guard gap != 0 else { return share }
        let odds = log(share / (1 - share)) + seriesShareWeight * gap
        return 1 / (1 + exp(-odds))
    }
}
