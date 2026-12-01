import Foundation

/// Keys include the unit because an emergency player can work on both sides of the ball.
extension Attack { var playedFilmKey: String { "offense/" + rawValue } }
extension Coverage { var playedFilmKey: String { "defense/" + rawValue } }

private extension StaffPlan {
    var offensiveFilmKey: String { offense.playedFilmKey }
    var defensiveFilmKey: String { defense.playedFilmKey }

    func filmKey(at position: Position) -> String? {
        switch position {
        case .qb, .rb, .wr, .te, .ot, .og, .c: return offensiveFilmKey
        case .edge, .dt, .lb, .cb, .s: return defensiveFilmKey
        case .k, .p: return nil
        }
    }
}

extension GameRecord {
    /// Count the installed systems on the actual units, including the separate two-point snap.
    /// A pressure call or an audible remains part of the game-day coach's system.
    mutating func fileSchemeFilm(home: StaffPlan, away: StaffPlan) {
        let homeAttack = home.offensiveFilmKey, awayAttack = away.offensiveFilmKey
        let homeDefense = home.defensiveFilmKey, awayDefense = away.defensiveFilmKey
        var counts: [String: [Int: Int]] = [:]
        func observe(_ offense: [Int], _ defense: [Int], attackingClub: Int) {
            let attack = attackingClub == homeID ? homeAttack : awayAttack
            let coverage = attackingClub == homeID ? awayDefense : homeDefense
            for id in offense { counts[attack, default: [:]][id, default: 0] += 1 }
            for id in defense { counts[coverage, default: [:]][id, default: 0] += 1 }
        }
        for play in events {
            switch play.kind {
            case .kickoff, .punt, .fieldGoal, .missedKick: break
            default: observe(play.offensiveUnit, play.defensiveUnit, attackingClub: play.offenseID)
            }
            if let attempt = play.scrimmageTry, let club = play.scoringTeam {
                observe(attempt.offense, attempt.defense, attackingClub: club)
            }
        }
        for (scheme, participants) in counts {
            for (id, snaps) in participants {
                if players[id]?.schemeSnaps == nil { players[id]?.schemeSnaps = [:] }
                players[id]?.schemeSnaps?[scheme] = snaps
            }
        }
    }
}

extension Career {
    /// Official regular-season work in this or the previous personnel year. Old lines with
    /// no installed scheme, roster membership and special-teams work supply no scheme snaps.
    func matchingSchemeSnaps(for player: Athlete, observer: Int) -> Int {
        guard clubs.indices.contains(observer), let key = clubs[observer].plan.filmKey(at: player.position) else { return 0 }
        let current = year == personnelYear ? statistics[player.id]?.schemeSnaps?[key] ?? 0 : 0
        let previousYear = personnelYear - 1
        let previous = market?.lastSeason[player.id] ?? priorSeasons(player.id).last { $0.year == previousYear }?.line
        return current + (previous?.schemeSnaps?[key] ?? 0)
    }
}
