import Foundation

struct WaiverNotice: Equatable, Codable {
    let name: String
    let former, winner: String?
}

public struct WeeklyWaiverReport {
    public struct Result: Identifiable {
        public let id: Int
        public let name, clubs, period: String
        /// Missing when an older save recorded only the player's name.
        public let playerID: Int?
    }
    public let available: [WaiverPlayer]
    public private(set) var claimed: [Result] = []
    public private(set) var cleared: [Result] = []

    init(career: Career) {
        available = career.market?.reserves?.waivers ?? []
        let history = career.market?.transactions(in: career.year) ?? []
        for (i, entry) in history.enumerated().reversed() {
            let period: String
            switch (entry.phase, entry.week) {
            case (.season, career.week): period = "This week"
            case (.season, career.week - 1) where career.week > 1: period = "Last week"
            case (.camp, _) where career.week == 1: period = "Camp"
            default: continue
            }
            guard let notice = entry.waiver ?? Self.legacyNotice(entry, clubs: career.clubs) else { continue }
            let player = entry.playerIDs?.count == 1 ? entry.playerIDs?.first : nil
            if let winner = notice.winner {
                let route = notice.former.map { "\($0) → \(winner)" } ?? winner
                claimed.append(Result(id: i, name: notice.name, clubs: route, period: period, playerID: player))
            } else {
                cleared.append(Result(id: i, name: notice.name, clubs: notice.former ?? "", period: period, playerID: player))
            }
        }
    }

    // Saves from before the report store these two league notices in the transaction log.
    private static func legacyNotice(_ entry: LeagueTransaction, clubs: [GameClub]) -> WaiverNotice? {
        let text = entry.summary
        let suffix = " cleared waivers."
        if text.hasSuffix(suffix) {
            let former = entry.clubIDs?.first.flatMap { clubs.indices.contains($0) ? clubs[$0].name : nil }
            return WaiverNotice(name: String(text.dropLast(suffix.count)), former: former, winner: nil)
        }
        guard text.hasSuffix("."), let start = text.range(of: " claimed "),
              let end = text.range(of: " on waivers from ", range: start.upperBound..<text.endIndex) else { return nil }
        return WaiverNotice(name: String(text[start.upperBound..<end.lowerBound]),
                            former: String(text[end.upperBound...].dropLast()), winner: String(text[..<start.lowerBound]))
    }
}

public extension Career {
    var weeklyWaiverReport: WeeklyWaiverReport { WeeklyWaiverReport(career: self) }

    /// How the claims a club filed came out when waivers settled as last week was played (#511): won, lost
    /// to another club, or expired. Read from the transaction log, so nothing new is saved.
    func waiverClaimResults(for club: Int) -> [String] {
        guard let ledger = market, ledger.phase == .season, week > 1, clubs.indices.contains(club) else { return [] }
        let own = clubs[club].name
        return (ledger.transactions(in: ledger.newsYear ?? year) ?? []).compactMap { entry -> String? in
            guard entry.phase == .season, entry.week == week - 1, entry.clubIDs?.contains(club) == true else { return nil }
            if entry.summary.hasPrefix("Claim expired for ") { return entry.summary }
            // The club that waived the player hears of it too, but filed no claim.
            guard let notice = entry.waiver, entry.clubIDs?.first != club, let winner = notice.winner else { return nil }
            return winner == own ? "Waiver claim won: \(notice.name)" : "Waiver claim lost: \(notice.name) went to \(winner)"
        }
    }
}

public extension LeagueMarket {
    var briefingNews: [String] {
        guard phase == .season else { return news }
        return news.filter { !$0.hasSuffix(" cleared waivers.") && !$0.contains(" on waivers from ") }
    }
}
