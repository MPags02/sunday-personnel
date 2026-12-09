import Foundation

public enum DecisiveScore: String {
    case extraPoint = "Winning extra point", twoPoint = "Winning two-point try"
    case defensiveTry = "Winning defensive two-point return"
    case fieldGoal = "Go-ahead field goal", touchdown = "Go-ahead touchdown"
    case scoringReturn = "Go-ahead return", safety = "Go-ahead safety"
}

public struct ScoringPlay: Codable, Equatable, Identifiable {
    public enum Action: String, Codable {
        case fieldGoal = "Field goal", rushing = "Rushing TD", receiving = "Receiving TD"
        case kickoff = "Kick return TD", punt = "Punt return TD", pick = "Interception return TD"
        case recovery = "Fumble recovery TD", safety = "Safety", touchdown = "Touchdown"
        case blockedKick = "Blocked field goal return TD"
        case blockedPunt = "Blocked punt return TD"
    }

    public let id, clubID, quarter, seconds, points, awayScore, homeScore: Int
    public let action: Action
    public let scorer, passer, yards: Int?
    public let conversion: String?
    public private(set) var scoringSeconds: Int?
    public private(set) var conversionKicker: Int?
    public private(set) var conversionFinisher: Int?
    public private(set) var defensiveTryReturn: DefensiveTryReturn?
    public private(set) var muffedPuntRecovery: Bool?
    public fileprivate(set) var drive: ScoringDrive?

    init(_ play: PlayEvent, club: Int, awayScore: Int, homeScore: Int) {
        id = play.id; quarter = play.quarter; seconds = play.seconds; points = play.points
        clubID = club; self.awayScore = awayScore; self.homeScore = homeScore
        passer = play.kind == .completion && play.points >= 6 && play.contactFumble == nil ? play.passerID : nil
        conversion = play.conversionSummary
        scoringSeconds = play.scoringSeconds
        conversionKicker = play.extraPointKickerID
        conversionFinisher = play.points == 8 ? play.scrimmageTry?.finisherID : nil
        defensiveTryReturn = play.defensiveTryReturn
        if play.points == 2 {
            action = .safety; scorer = play.kind == .sack && play.contactFumble == nil ? play.defenderID : nil; yards = nil
        } else if let loose = play.contactFumble {
            // The loose ball was carried or recovered into the end zone.
            action = .recovery; scorer = loose.recoveredBy; yards = loose.advance
        } else {
            switch play.kind {
            case .fieldGoal: action = .fieldGoal; scorer = play.carrierID; yards = 117 - play.spot
            case .completion: action = .receiving; scorer = play.targetID; yards = play.yards
            case .run, .scramble, .kneel: action = .rushing; scorer = play.carrierID; yards = play.yards
            case .kickoff: action = .kickoff; scorer = play.returnerID; yards = play.returnYards
            case .punt where play.puntBlock?.touchdown == true:
                action = .blockedPunt; scorer = play.puntBlock?.recovererID; yards = play.puntBlock?.returnYards
            case .punt:
                if let muff = play.puntChart?.muff, muff.lost {
                    action = .recovery; scorer = muff.recovererID; yards = nil; muffedPuntRecovery = true
                } else { action = .punt; scorer = play.returnerID; yards = play.returnYards }
            case .interception: action = .pick; scorer = play.returnerID ?? play.defenderID; yards = play.returnYards
            case .missedKick where play.fieldGoalBlock?.touchdown == true:
                action = .blockedKick; scorer = play.fieldGoalBlock?.recovererID; yards = play.fieldGoalBlock?.returnYards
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

    public func conversionDetail(name: (Int) -> String, clubName: ((Int) -> String)? = nil) -> String? {
        if let result = defensiveTryReturn {
            let cause = result.source == .blockedKick ? "Blocked extra point" : "Intercepted two-point pass"
            let team = clubName.map { " · " + $0(result.clubID) } ?? ""
            return "\(cause) · \(name(result.returnerID)) returned for 2" + team
        }
        guard let conversion else { return nil }
        return (conversionKicker ?? conversionFinisher).map { conversion + " · " + name($0) } ?? conversion
    }

    public var score: String { "\(awayScore)–\(homeScore)" }

    public func points(for club: Int) -> Int {
        (club == clubID ? points : 0) + (defensiveTryReturn?.clubID == club ? 2 : 0)
    }

    private func beforeScore(home: Int) -> (away: Int, home: Int) {
        let homePoints = points(for: home)
        return (awayScore - (points + (defensiveTryReturn == nil ? 0 : 2) - homePoints), homeScore - homePoints)
    }

    /// Margins seen by the touchdown/scoring club, in the order the points were awarded.
    fileprivate func margins(home: Int) -> (before: Int, afterSix: Int, after: Int) {
        let before = beforeScore(home: home)
        let direction = clubID == home ? 1 : -1
        let start = (before.home - before.away) * direction
        return (start, start + 6, (homeScore - awayScore) * direction)
    }

    public func scoreChange(home: Int) -> String {
        let before = beforeScore(home: home)
        let start = "\(before.away)–\(before.home)"
        let margin = margins(home: home)
        if defensiveTryReturn != nil || (points > 6 && margin.after >= 0 && margin.afterSix <= 0) {
            let td = clubID == home ? "\(before.away)–\(before.home + 6)" : "\(before.away + 6)–\(before.home)"
            return "\(start) → \(td) → \(score)"
        }
        return "\(start) → \(score)"
    }

    public func decidingScorer(_ decision: DecisiveScore?, name: (Int) -> String) -> String? {
        if decision == .defensiveTry, let result = defensiveTryReturn { return name(result.returnerID) + " · defensive two-point return" }
        if decision == .extraPoint, let conversionKicker { return name(conversionKicker) + " · winning extra point" }
        if decision == .twoPoint, let conversionFinisher { return name(conversionFinisher) + " · winning two-point try" }
        if decision == .extraPoint || decision == .twoPoint { return decision?.rawValue }
        return nil
    }

    public func headline(decision: DecisiveScore?, name: (Int) -> String) -> String {
        if let winner = decidingScorer(decision, name: name) { return winner }
        if let returned = defensiveTryReturn {
            let touchdown = scorer.map { name($0) + " TD" } ?? "Touchdown"
            return touchdown + " · " + name(returned.returnerID) + " returns try for 2"
        }
        return description(name: name)
    }

    public func description(name: (Int) -> String) -> String {
        let label = muffedPuntRecovery == true ? "Muffed punt recovery TD" : action.rawValue
        var facts = [scorer.map(name), (yards.map { "\($0)-yard " + label.prefix(1).lowercased() + label.dropFirst() } ?? label)].compactMap { $0 }
        if let passer { facts.append("from " + name(passer)) }
        return facts.joined(separator: " · ")
    }

    public func change(home: Int) -> String {
        let margin = margins(home: home)
        let after = margin.after, before = margin.before
        if defensiveTryReturn != nil {
            if margin.afterSix > 0 && after < 0 { return "TD takes lead · Defense retakes lead" }
            if margin.afterSix == 0 { return "TD ties game · Defense takes lead" }
            if after == 0 { return "Defensive return ties the game" }
            if before <= 0 && after > 0 { return "TD takes lead · Defense gets two back" }
            return "Touchdown · Defense returns try for two"
        }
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
            if let result = play.defensiveTryReturn, result.clubID == scorer || (result.clubID != home && result.clubID != away) { return nil }
            homeScore += play.points(for: home)
            awayScore += play.points(for: away)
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
            let row = entries[winner]
            let defenseWonOnTry = row.defensiveTryReturn != nil && row.margins(home: home).after < 0
            if !defenseWonOnTry { entries[winner].drive = ScoringDrive(scoringIndex: snap, events: events) }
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
            guard row.quarter >= 4 else { return false }
            let margin = row.margins(home: home)
            if (row.clubID == home) == homeWon { return margin.before <= 0 && margin.after > 0 }
            return row.defensiveTryReturn != nil && margin.afterSix >= 0 && margin.after < 0
        }
    }

    public func decisivePlay(home: Int) -> ScoringPlay? {
        Self.decisiveIndex(plays, home: home).map { plays[$0] }
    }

    public func decidingScore(for row: ScoringPlay, home: Int) -> DecisiveScore? {
        guard decisivePlay(home: home)?.id == row.id else { return nil }
        let margin = row.margins(home: home)
        if row.defensiveTryReturn != nil && margin.after < 0 { return .defensiveTry }
        if row.points > 6 && margin.afterSix <= 0 {
            return row.points == 7 ? .extraPoint : .twoPoint
        }
        if row.muffedPuntRecovery == true { return .touchdown }
        switch row.action {
        case .fieldGoal: return .fieldGoal
        case .kickoff, .punt, .pick, .recovery, .blockedKick: return .scoringReturn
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

public struct ArchivedFilmPlayback {
    public let clips, keyPlays: [PlayEvent]
    public let summary: GameScoringSummary?
}

public extension FilmEntry {
    var recordedScoringSummary: GameScoringSummary? { scoringSummary(from: plays) }

    func loadPlayback() -> ArchivedFilmPlayback {
        let clips = plays
        return ArchivedFilmPlayback(clips: clips, keyPlays: keyPlays(from: clips), summary: scoringSummary(from: clips))
    }

    private func scoringSummary(from clips: [PlayEvent]) -> GameScoringSummary? {
        scoringSummary?.restoring(clips) ?? GameScoringSummary(events: clips, home: home, away: away,
                                                              finalHome: homePoints, finalAway: awayPoints, completeFilm: false)
    }
}

extension PlayEvent {
    var conversionSummary: String? {
        guard points >= 6 else { return nil }
        if tryBlockerID != nil { return "Extra point blocked" }
        if scrimmageTry?.interceptedBy != nil { return "Two-point pass intercepted" }
        if let result = scrimmageTry?.passWindow?.result {
            switch result {
            case .sacked: return "Sack on two-point try"
            case .discarded: return "Two-point pass thrown away"
            case .stopped: return "Two-point catch stopped short"
            default: break
            }
        }
        if points == 7 { return "Extra point good" }
        if points == 8 { return "Two-point try good" }
        if detail.contains("extra point missed") { return "Extra point missed" }
        if detail.contains("Two-point try failed") { return "Two-point try failed" }
        return nil
    }
}
