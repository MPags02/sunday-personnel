import Foundation

public struct ScoringPlay: Codable, Equatable, Identifiable {
    public enum Action: String, Codable {
        case fieldGoal = "Field goal", rushing = "Rushing TD", receiving = "Receiving TD"
        case kickoff = "Kick return TD", punt = "Punt return TD", pick = "Interception return TD"
        case recovery = "Fumble recovery TD", safety = "Safety", touchdown = "Touchdown"
    }

    public let id, clubID, quarter, seconds, points, awayScore, homeScore: Int
    public let action: Action
    public let scorer, passer, yards: Int?
    public let conversion: String?

    init(_ play: PlayEvent, club: Int, awayScore: Int, homeScore: Int) {
        id = play.id; quarter = play.quarter; seconds = play.seconds; points = play.points
        clubID = club; self.awayScore = awayScore; self.homeScore = homeScore
        passer = play.kind == .completion && play.points >= 6 ? play.passerID : nil
        conversion = play.conversionSummary
        if play.points == 2 {
            action = .safety; scorer = play.kind == .sack ? play.defenderID : nil; yards = nil
        } else {
            switch play.kind {
            case .fieldGoal: action = .fieldGoal; scorer = play.carrierID; yards = 117 - play.spot
            case .completion: action = .receiving; scorer = play.targetID; yards = play.yards
            case .run, .scramble, .kneel: action = .rushing; scorer = play.carrierID; yards = play.yards
            case .kickoff: action = .kickoff; scorer = play.returnerID; yards = play.returnYards
            case .punt: action = .punt; scorer = play.returnerID; yards = play.returnYards
            case .interception: action = .pick; scorer = play.returnerID ?? play.defenderID; yards = play.returnYards
            case .fumble: action = .recovery; scorer = play.returnerID ?? (club == play.offenseID ? nil : play.defenderID); yards = play.returnYards
            default: action = .touchdown; scorer = nil; yards = nil
            }
        }
    }

    public var clock: String { String(format: "%@ %d:%02d", quarter > 4 ? "OT\(quarter - 4)" : "Q\(quarter)", seconds / 60, seconds % 60) }
    public var score: String { "\(awayScore)–\(homeScore)" }

    public func scoreChange(home: Int) -> String {
        let before = clubID == home ? "\(awayScore)–\(homeScore - points)" : "\(awayScore - points)–\(homeScore)"
        return "\(before) → \(score)"
    }

    public func description(name: (Int) -> String) -> String {
        var facts = [scorer.map(name), (yards.map { "\($0)-yard " + action.rawValue.prefix(1).lowercased() + action.rawValue.dropFirst() } ?? action.rawValue)].compactMap { $0 }
        if let passer { facts.append("from " + name(passer)) }
        return facts.joined(separator: " · ")
    }

    public func change(home: Int) -> String {
        let forHome = clubID == home
        let after = forHome ? homeScore - awayScore : awayScore - homeScore
        let before = after - points
        if after == 0 { return "Ties the game" }
        if awayScore + homeScore == points { return "Opens the scoring" }
        if before <= 0 && after > 0 { return "Takes the lead" }
        return after > 0 ? "Extends the lead" : "Cuts the deficit"
    }
}

public struct GameScoringSummary: Codable, Equatable {
    public let plays: [ScoringPlay]
    public let finalQuarter: Int?

    init?(events: [PlayEvent], home: Int, away: Int, finalHome: Int, finalAway: Int, completeFilm: Bool) {
        var homeScore = 0, awayScore = 0, entries: [ScoringPlay] = []
        var scored = Set<Int>()
        for play in events where play.points > 0 {
            guard scored.insert(play.id).inserted else { return nil }
            guard let scorer = play.scoringTeam, scorer == home || scorer == away else { return nil }
            if scorer == home { homeScore += play.points } else { awayScore += play.points }
            entries.append(ScoringPlay(play, club: scorer, awayScore: awayScore, homeScore: homeScore))
        }
        // Older highlight reels only establish the running score if they account for every point.
        guard homeScore == finalHome, awayScore == finalAway else { return nil }
        plays = entries
        let last = events.last?.quarter
        finalQuarter = completeFilm ? last : nil
    }

    public var finalLabel: String {
        guard let q = finalQuarter else { return plays.contains { $0.quarter > 4 } ? "Final / OT" : "Final" }
        return q <= 4 ? "Final" : q == 5 ? "Final / OT" : "Final / \(q - 4)OT"
    }
}

public extension GameRecord {
    var scoringSummary: GameScoringSummary? {
        GameScoringSummary(events: events, home: homeID, away: awayID, finalHome: homePoints, finalAway: awayPoints, completeFilm: true)
    }
}

public extension FilmEntry {
    var recordedScoringSummary: GameScoringSummary? {
        scoringSummary ?? GameScoringSummary(events: plays, home: home, away: away, finalHome: homePoints, finalAway: awayPoints, completeFilm: false)
    }
}

extension PlayEvent {
    var conversionSummary: String? {
        guard points >= 6 else { return nil }
        if points == 7 { return "Extra point good" }
        if points == 8 { return "Two-point try good" }
        if detail.contains("extra point missed") { return "Extra point missed" }
        if detail.contains("Two-point try failed") { return "Two-point try failed" }
        return nil
    }
}
