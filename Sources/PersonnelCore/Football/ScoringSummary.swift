import Foundation

public enum DecisiveScore: String {
    case extraPoint = "Winning extra point", twoPoint = "Winning two-point try"
    case fieldGoal = "Go-ahead field goal", touchdown = "Go-ahead touchdown"
    case scoringReturn = "Go-ahead return", safety = "Go-ahead safety"
}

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
    public private(set) var scoringSeconds: Int?
    public private(set) var conversionKicker: Int?
    public fileprivate(set) var drive: ScoringDrive?

    init(_ play: PlayEvent, club: Int, awayScore: Int, homeScore: Int) {
        id = play.id; quarter = play.quarter; seconds = play.seconds; points = play.points
        clubID = club; self.awayScore = awayScore; self.homeScore = homeScore
        passer = play.kind == .completion && play.points >= 6 ? play.passerID : nil
        conversion = play.conversionSummary
        scoringSeconds = play.scoringSeconds
        conversionKicker = play.extraPointKickerID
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

    public var clock: String {
        let time = scoringSeconds ?? seconds
        let value = String(format: "%@ %d:%02d", quarter > 4 ? "OT\(quarter - 4)" : "Q\(quarter)", time / 60, time % 60)
        return scoringSeconds == nil ? value + " snap" : value
    }

    fileprivate mutating func recoverClockAndKicker(from snap: PlayEvent?, following: PlayEvent?) {
        if conversionKicker == nil { conversionKicker = snap?.extraPointKickerID }
        if scoringSeconds == nil { scoringSeconds = snap?.scoringSeconds }
        if scoringSeconds == nil, let following, following.kind == .kickoff, following.quarter == quarter,
           following.id == id + 1, following.seconds <= seconds {
            scoringSeconds = following.seconds
        }
    }

    public func conversionDetail(name: (Int) -> String) -> String? {
        conversion.map { value in conversionKicker.map { value + " · " + name($0) } ?? value }
    }
    public var score: String { "\(awayScore)–\(homeScore)" }

    public func scoreChange(home: Int) -> String {
        let before = clubID == home ? "\(awayScore)–\(homeScore - points)" : "\(awayScore - points)–\(homeScore)"
        let margin = (homeScore - awayScore) * (clubID == home ? 1 : -1)
        if points > 6, margin >= 0, margin - points + 6 <= 0 {
            let tryPoints = points - 6
            let tiedOrTrailing = clubID == home ? "\(awayScore)–\(homeScore - tryPoints)" : "\(awayScore - tryPoints)–\(homeScore)"
            return "\(before) → \(tiedOrTrailing) → \(score)"
        }
        return "\(before) → \(score)"
    }

    public func decidingScorer(_ decision: DecisiveScore?, name: (Int) -> String) -> String? {
        if decision == .extraPoint, let conversionKicker { return name(conversionKicker) + " · winning extra point" }
        if decision == .extraPoint || decision == .twoPoint { return decision?.rawValue }
        return nil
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
        if points > 6 {
            let afterTouchdown = before + 6
            let tryName = points == 7 ? "Extra point" : "Two-point try"
            if afterTouchdown < 0 && after == 0 { return tryName + " ties the game" }
            if afterTouchdown == 0 && after > 0 { return "TD ties game · " + tryName + " takes lead" }
            if afterTouchdown < 0 && after > 0 { return tryName + " takes the lead" }
        }
        if after == 0 { return "Ties the game" }
        if awayScore + homeScore == points { return "Opens the scoring" }
        if before <= 0 && after > 0 { return "Takes the lead" }
        return after > 0 ? "Extends the lead" : "Cuts the deficit"
    }
}

public struct ScoringDrive: Codable, Equatable {
    public let offensiveSnaps, netYards: Int

    fileprivate init?(scoringIndex: Int, events: [PlayEvent]) {
        let score = events[scoringIndex]
        guard [.fieldGoal, .completion, .run, .scramble, .kneel].contains(score.kind),
              score.scoringTeam == score.offenseID else { return nil }
        var start = scoringIndex
        while start > 0 {
            let previous = events[start - 1]
            guard previous.offenseID == score.offenseID, previous.points == 0,
                  previous.quarter != 2 || events[start].quarter != 3,
                  ![.kickoff, .punt, .fieldGoal, .missedKick, .interception, .fumble].contains(previous.kind) else { break }
            start -= 1
        }
        let snaps = events[start...scoringIndex].filter {
            [.run, .completion, .incompletion, .sack, .scramble, .kneel].contains($0.kind)
        }.count
        guard snaps > 0 else { return nil }
        offensiveSnaps = snaps
        netYards = (score.kind == .fieldGoal ? score.spot : 100) - events[start].spot
    }

    public var label: String {
        "Go-ahead drive · \(offensiveSnaps) offensive \(offensiveSnaps == 1 ? "snap" : "snaps") · \(netYards) net yd"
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
        let film = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for index in entries.indices {
            let id = entries[index].id
            entries[index].recoverClockAndKicker(from: film[id], following: film[id + 1])
        }
        if completeFilm, let winner = Self.decisiveIndex(entries, home: home),
           let snap = events.firstIndex(where: { $0.id == entries[winner].id }) {
            entries[winner].drive = ScoringDrive(scoringIndex: snap, events: events)
        }
        plays = entries
        let last = events.last?.quarter
        finalQuarter = completeFilm ? last : nil
    }

    private init(plays: [ScoringPlay], finalQuarter: Int?) {
        self.plays = plays
        self.finalQuarter = finalQuarter
    }

    fileprivate func restoring(_ clips: [PlayEvent]) -> Self {
        let film = Dictionary(clips.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var entries = plays
        for index in entries.indices {
            let id = entries[index].id
            entries[index].recoverClockAndKicker(from: film[id], following: film[id + 1])
        }
        return Self(plays: entries, finalQuarter: finalQuarter)
    }

    private static func decisiveIndex(_ rows: [ScoringPlay], home: Int) -> Int? {
        guard let last = rows.last, last.homeScore != last.awayScore else { return nil }
        let homeWon = last.homeScore > last.awayScore
        return rows.indices.last { i in
            let row = rows[i]
            let margin = (row.homeScore - row.awayScore) * (homeWon ? 1 : -1)
            return row.quarter >= 4 && (row.clubID == home) == homeWon && margin > 0 && margin - row.points <= 0
        }
    }

    public func decisivePlay(home: Int) -> ScoringPlay? {
        Self.decisiveIndex(plays, home: home).map { plays[$0] }
    }

    public func decidingScore(for row: ScoringPlay, home: Int) -> DecisiveScore? {
        guard decisivePlay(home: home)?.id == row.id else { return nil }
        let margin = (row.homeScore - row.awayScore) * (row.clubID == home ? 1 : -1)
        if row.points > 6 && margin - row.points + 6 <= 0 {
            return row.points == 7 ? .extraPoint : .twoPoint
        }
        switch row.action {
        case .fieldGoal: return .fieldGoal
        case .kickoff, .punt, .pick, .recovery: return .scoringReturn
        case .safety: return .safety
        default: return .touchdown
        }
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
        scoringSummary?.restoring(plays) ?? GameScoringSummary(events: plays, home: home, away: away, finalHome: homePoints, finalAway: awayPoints, completeFilm: false)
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
