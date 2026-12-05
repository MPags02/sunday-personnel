import Foundation

/// A rival head coach dismissed during the season, and the coordinator who took over as interim (#397).
public struct InSeasonDismissal: Codable, Equatable {
    public let year, week, club: Int
    public let wins, losses, ties: Int
    public let formerID: Int
    public let formerName: String
    public let interimID: Int
    public let interimName: String

    public var record: String { ties > 0 ? "\(wins)-\(losses)-\(ties)" : "\(wins)-\(losses)" }
}

extension JobOpening {
    /// Wins the owner needs this season for the mandate to be met.
    var winsForMandate: Int {
        switch targetWins {
        case 12...: return 11
        case 10...: return 10
        case 8...: return 9
        default: return targetWins
        }
    }
}

extension Career {
    /// After each regular-season week from Week 4 through Week 16, a rival owner whose season is lost can stop
    /// waiting for the review and dismiss the head coach now (#397). Only an owner already out of patience,
    /// or one watching a collapse, acts early. A coordinator takes over as interim and calls his side of the
    /// ball for the rest of the season, and an assistant from his own staff runs his old system.
    /// The GM's own club is never touched: he controls his staff.
    mutating func reviewRivalHeadCoachesInSeason() {
        guard (4...16).contains(week), var front = staffOffice, !front.retired else { return }
        let finished = schedule.filter { $0.week <= week && $0.played }
        var changed: [Int] = []
        for id in clubs.indices where id != userClub {
            guard front.inSeasonDismissals?.contains(where: { $0.year == year && $0.club == id }) != true else { continue }
            let games = finished.filter { $0.includes(id) }
            let wins = games.filter { $0.winner == id }.count
            let ties = games.filter { $0.winner == nil }.count
            let losses = games.count - wins - ties
            guard games.count >= 4 else { continue }
            let share = (Double(wins) + 0.5 * Double(ties)) / Double(games.count)
            let office = offices[id]
            let projected = Double(wins) + 0.5 * Double(ties) + share * Double(max(0, 17 - games.count))
            guard share <= 0.34, projected < Double(office.winsForMandate) - 1.5 else { continue }
            // Missing this target would cost the coach his job at the review anyway, or the bottom has fallen out.
            let reviewPressure = front.pressure[id] + 1
            let urgency: Double
            if reviewPressure >= office.patience { urgency = 0.10 + 0.05 * Double(reviewPressure - office.patience) }
            else if share <= 0.15 && games.count >= 6 { urgency = 0.03 }
            else { continue }
            // An owner wants more of the season on film before he acts on it.
            let evidence = min(1, Double(games.count - 3) / 6)
            var owner = RandomSource(seed: leagueSeed ^ 0x51c7_e2a0_9d34_b86f
                ^ (UInt64(year) &* 0xd1b54a32d192ed03) ^ (UInt64(week) &* 0x8cb92ba72f3d8dd7) ^ (UInt64(id) &* 0x9e3779b97f4a7c15))
            guard owner.unit() < urgency * evidence else { continue }
            guard let headSeat = front.staffs[id].firstIndex(where: { $0.role == .head }) else { continue }
            let head = front.staffs[id][headSeat]
            // The coordinator the owner trusts most steps up for the rest of the season.
            guard let seat = front.staffs[id].indices.filter({ [.offense, .defense].contains(front.staffs[id][$0].role) })
                .max(by: { (front.staffs[id][$0].adaptation + front.staffs[id][$0].teaching, front.staffs[id][$1].id)
                    < (front.staffs[id][$1].adaptation + front.staffs[id][$1].teaching, front.staffs[id][$0].id) }) else { continue }
            let interim = front.staffs[id][seat]
            var acting = interim
            acting.role = .head
            acting.mentor = head.name
            if interim.role == .defense { acting.callsOffense = false }
            // An assistant already on the staff covers his seat. He is not taken from the coaches on the market.
            var assistant = StaffMember.generate(front.nextID, interim.role, random: &owner)
            front.nextID += 1
            assistant.mentor = interim.name
            // He keeps running the system the interim ran.
            assistant.attack = interim.attack
            assistant.defense = interim.defense
            front.staffs[id][headSeat] = acting
            front.staffs[id][seat] = assistant
            front.actingCoordinators?.removeAll { $0.club == id }
            front.candidates.append(head)
            for member in [acting, assistant] {
                front.record(member, at: id, from: nil, year: year)
                if let record = front.appointments?.indices.last { front.appointments?[record].acting = true }
            }
            if front.inSeasonDismissals == nil { front.inSeasonDismissals = [] }
            front.inSeasonDismissals?.append(InSeasonDismissal(year: year, week: week, club: id, wins: wins, losses: losses, ties: ties,
                formerID: head.id, formerName: head.name, interimID: interim.id, interimName: interim.name))
            front.pressure[id] = 0
            changed.append(id)
        }
        staffOffice = front
        for id in changed { refreshScheme(id) }
    }
}
