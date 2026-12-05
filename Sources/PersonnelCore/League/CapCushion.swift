import Foundation

extension Career {
    /// Cap room a rival keeps unspent (#348). NFL clubs open the season with room for injury replacements and
    /// waiver claims, and a club told to rebuild banks more, since unused room carries into the next league year
    /// (#271). The reserve comes out of planned room, never out of a veteran's deal: in spring it trims what a club plans
    /// to spend on depth and what its camp roster fill may pay, while any deal the club agrees still fits its full room, so
    /// productive veterans are not left unsigned to keep it. In season it pays for a lost starter: a signing at a position
    /// short of healthy starters may spend it, other moves leave it alone, and a minimum deal always fits. The GM's club
    /// keeps whatever room the GM chooses.
    func rivalCapCushion(for club: GameClub, signing position: Position? = nil, in ledger: LeagueMarket) -> Int {
        guard club.id != userClub, offices.indices.contains(club.id) else { return 0 }
        if !ledger.phase.preparesNextSeason {
            guard let position else { return 0 }
            let healthy = club.players.filter { $0.position == position && $0.weeksOut == 0 }.count
            if healthy < position.startingJobs(in: club.plan) { return 0 }
        }
        // A contender keeps 2% of the cap. Each win its owner's target sits below a title mandate banks another 0.5%.
        let banked = max(0, 12 - offices[club.id].targetWins)
        return ledger.cap * (40 + 10 * banked) / 2_000
    }
}
