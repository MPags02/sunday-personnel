import Foundation

extension Career {
    /// Regular-season wins and games played so far.
    func seasonRecordForOwner(_ club: Int) -> (wins: Int, games: Int) {
        let games = schedule.filter { $0.played && $0.week <= 18 && $0.includes(club) }
        return (games.filter { $0.winner == club }.count, games.count)
    }

    /// The interim head coach a rival named after firing its head coach during this season, if any (#397).
    func midseasonInterim(at club: Int, season: Int) -> CoachAppointment? {
        staffOffice?.appointments?.last { $0.year == season && $0.club == club && $0.role == .head && $0.acting == true }
    }

    /// An owner who can already see the season costing his head coach the job can make the change during it (#397).
    /// Only rivals: the GM's own job keeps its end-of-season review. The coach must be past his first season and
    /// already on notice from a missed target, the club under a .250 record after at least six games, and the owner's
    /// review at that pace must open the job.
    func rivalDismissesHeadCoachInSeason(_ id: Int) -> Bool {
        guard id != userClub, let front = staffOffice, offices.indices.contains(id), front.pressure.indices.contains(id),
              let head = front.staffs[id].first(where: { $0.role == .head }), midseasonInterim(at: id, season: year) == nil else { return false }
        if let hired = front.appointments?.last(where: { $0.club == id && $0.role == .head && $0.person == head.id }), hired.year >= year - 1 {
            return false
        }
        let record = seasonRecordForOwner(id)
        let losses = record.games - record.wins
        // Only a coach already on notice from an earlier missed target: a first bad start waits for the review.
        guard front.pressure[id] >= 1, record.games >= 6, record.wins * 4 < record.games else { return false }
        let pace = offices[id].rivalPressureAfterReview(front.pressure[id], met: false, wins: record.wins, losses: losses)
        return pace >= offices[id].patience
    }

    /// Rivals that have seen enough fire the head coach and name an interim from the staff. The interim keeps calling
    /// what the club already runs, so the scheme holds for the rest of the season. The job opens at the season review.
    /// The interim comes from a stream seeded by the club and year, so nothing is drawn from the league's stream.
    mutating func reviewRivalHeadCoachesInSeason() {
        guard var front = staffOffice else { return }
        for id in clubs.indices where rivalDismissesHeadCoachInSeason(id) {
            guard let index = front.staffs[id].firstIndex(where: { $0.role == .head }) else { continue }
            let former = front.staffs[id][index]
            var stream = RandomSource(seed: (UInt64(year) << 20) ^ (UInt64(id) << 8) ^ 0x3d9f_2a61_c45b_e807)
            var interim = StaffMember.generate(front.nextID, .head, random: &stream)
            front.nextID += 1
            interim.attack = former.attack
            interim.defense = former.defense
            interim.callsOffense = former.callsOffense
            interim.teaching = min(interim.teaching, 70)
            interim.adaptation = min(interim.adaptation, 70)
            interim.evaluation = min(interim.evaluation, 70)
            front.staffs[id][index] = interim
            front.candidates.append(former)
            front.record(interim, at: id, from: nil, year: year)
            if let last = front.appointments?.indices.last { front.appointments?[last].acting = true }
            staffOffice = front
            refreshScheme(id)
            front = staffOffice ?? front
            let record = seasonRecordForOwner(id)
            market?.appendNews("The \(clubs[id].name) fired head coach \(former.name) after a \(record.wins)–\(record.games - record.wins) start. \(interim.name) is the interim head coach.",
                               clubs: [id], headline: .coachingChange)
        }
        staffOffice = front
    }
}
