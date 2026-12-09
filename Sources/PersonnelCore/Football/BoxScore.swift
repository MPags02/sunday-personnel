import Foundation

public extension GameRecord {
    /// The game after its first plays. Nothing that happens later can affect the statistics.
    func through(_ count: Int) -> GameRecord {
        guard count < events.count else { return self }
        var partial = GameRecord(homeID: homeID, awayID: awayID)
        partial.playedFixture = playedFixture
        partial.chartsPassBreakups = chartsPassBreakups
        partial.chartsSackProtection = chartsSackProtection
        partial.chartsLinePassSnaps = chartsLinePassSnaps
        partial.chartsMultiplePressures = chartsMultiplePressures
        for play in events.prefix(max(0, count)) { partial.append(play) }
        return partial
    }

    func participants(for club: Int) -> [Int] {
        guard club == homeID || club == awayID else { return [] }
        var ids = Set<Int>()
        for play in events {
            ids.formUnion(play.offenseID == club ? play.offensiveUnit : play.defensiveUnit)
            guard let scoringClub = play.scoringTeam else { continue }
            if let unit = play.scrimmageTry { ids.formUnion(scoringClub == club ? unit.offense : unit.defense) }
            guard let kicker = play.extraPointKickerID else { continue }
            if scoringClub == club {
                ids.insert(kicker)
                if let unit = play.extraPointPersonnel { ids.formUnion(unit.kicking) }
            } else if let unit = play.extraPointPersonnel {
                ids.formUnion(unit.rushing)
            }
        }
        return ids.filter { players[$0] != nil }.sorted { a, b in
            let first = players[a]?.snaps ?? 0, second = players[b]?.snaps ?? 0
            return first == second ? a < b : first > second
        }
    }
}

/// The revealed box score for one immutable game. Reveal only the additional plays when the viewer advances.
struct BroadcastBoxScore {
    private let game: GameRecord
    private(set) var record: GameRecord

    init(game: GameRecord) {
        self.game = game
        record = game.through(0)
    }

    mutating func reveal(through count: Int) {
        let revealed = record.events.count
        guard count > revealed else { return }
        if count >= game.events.count {
            record = game
            return
        }
        for play in game.events[revealed..<count] { record.append(play) }
    }
}

public extension PlayEvent {
    var turnoverLostBy: Int? {
        // The receiving team had the ball when its returner lost it.
        if kind == .punt, contactFumble?.lost == true { return puntChart?.receivingClub }
        if kind == .interception || kind == .fumble || contactFumble?.lost == true { return offenseID }
        guard let chart = puntChart, chart.muff?.lost == true else { return nil }
        return chart.receivingClub
    }

    var filmClubID: Int { (points > 0 ? scoringTeam : nil) ?? onside?.recoveringClub ?? offenseID }
    var showsOffensiveDown: Bool { kind != .kickoff && filmClubID == offenseID }
    var filmResult: String {
        if let muff = puntChart?.muff { return muff.lost ? "Muffed punt lost" : "Muffed punt retained" }
        if onside != nil { return "Onside recovery" }
        if sneak != nil { return kind == .fumble ? "QB sneak fumble" : "QB sneak" }
        if let readOption { return (readOption.kept ? "Option keep" : "Option handoff") + (kind == .fumble ? " fumble" : "") }
        if let contactFumble { return "\(kind.rawValue) · fumble \(contactFumble.lost ? "lost" : "retained")" }
        return kind.rawValue
    }
    var filmYards: String {
        if puntChart?.muff?.lost == true { return "\(yards) punt" }
        if let onside { return "\(onside.distance) kick" }
        if kind == .fieldGoal || kind == .missedKick { return "\(117 - spot) kick" }
        if kind == .interception { return returnYards.map { "\($0) return" } ?? "Not recorded" }
        if points >= 6, [.punt, .kickoff, .fumble].contains(kind), let returnYards { return "\(returnYards) return" }
        return String(yards)
    }

    var schemeSummary: String? {
        guard let attack, let coverage else { return nil }
        var note = "\(attack.rawValue) vs \(coverage.rawValue)"
        if pass != nil, let extraBlocker { note += extraBlocker ? " · Outlet stayed in protection" : " · Outlet released" }
        return note
    }

    func includes(player: Int) -> Bool {
        offensiveUnit.contains(player) || defensiveUnit.contains(player) ||
        [passerID, targetID, carrierID, defenderID, returnerID].contains(player)
    }

    func isSackTaken(by player: Int) -> Bool { kind == .sack && passerID == player }
}

public extension PlayerLine {
    var boxSummary: String { boxFacts.joined(separator: " · ") }

    var boxFacts: [String] {
        var parts: [String] = []
        if attempts > 0 || sacksTaken > 0 {
            parts.append("\(completions)/\(attempts) passing · \(passYards) yd · \(passTD) TD · \(interceptions) INT · \(sacksTaken) \(sacksTaken == 1 ? "sack" : "sacks") taken")
        }
        if rushes > 0 { parts.append("\(rushes) \(rushes == 1 ? "carry" : "carries") · \(rushYards) yd · \(rushTD) rush TD") }
        if targets > 0 { parts.append("\(catches)/\(targets) receiving · \(receivingYards) yd · \(receivingTD) rec TD") }
        if let depth = receivingDepthSummary { parts.append("Catches/targets · \(depth)") }
        if pressures > 0 || defensiveSacks > 0 { parts.append("\(pressures) pressures · \(defensiveSacks.formatted()) sacks") }
        if let count = passBreakups { parts.append("\(count) pass \(count == 1 ? "breakup" : "breakups")") }
        if let count = interceptionsMade { parts.append("\(count) defensive INT") }
        if fieldGoalAttempts > 0 { parts.append("\(fieldGoals)/\(fieldGoalAttempts) FG") }
        if let punting, punting.punts > 0 { parts.append(punting.summary) }
        if let contactFumbles { parts += contactFumbles.facts }
        if takeaways > 0 { parts.append("\(takeaways) takeaways") }
        if let returnYards { parts.append("\(returnYards) return yards") }
        if let count = onsideRecoveries { parts.append("\(count) onside \(count == 1 ? "recovery" : "recoveries")") }
        if let film, film.passBlocks > 0 { parts.append("\(film.pressuresAllowed) pressures on \(film.passBlocks) charted blocks") }
        if let work = film?.assignments?.secondRoutes { parts.append(work.receiving) }
        if let work = film?.assignments?.secondCoverage { parts.append(work.defending) }
        if let work = film?.assignments?.progressions { parts.append(work.summary) }
        if let work = film?.assignments?.pickups { parts.append(work.summary) }
        if let work = film?.assignments?.checkdowns { parts.append(work.summary) }
        return parts.isEmpty ? ["\(snaps) snaps"] : parts
    }
}

public enum BoxStat: String, CaseIterable {
    case points = "Points"
    case passing = "Gross passing yards"
    case rushing = "Rushing yards"
    case firstDowns = "First downs"
    case sacks = "Sacks taken"
    case turnovers = "Turnovers lost"
    case pressured = "Pressured dropbacks"
    case passesDefended = "Passes defended"
    case runSupport = "Safety in run support"
    case pickups = "Extra blocker pickups"
    case deepSafety = "Deep safety assignments"
    case checkdowns = "Checkdowns defended"
    case progressions = "QB progressions"
    case deep = "Deep attempts"
    case penalties = "Accepted penalties"
    case onside = "Onside kicks recovered"

    public var title: String { self == .deep ? "Throws to downfield routes" : rawValue }

    /// A contributing play can be worth zero or negative yards. Keep it in the film list.
    public func contribution(_ play: PlayEvent, for club: Int) -> Int? {
        if self == .points {
            let scored = play.points(for: club)
            return scored > 0 ? scored : nil
        }
        if self == .passesDefended {
            let defended = play.pass?.breakupByID != nil || (play.kind == .interception && play.defenderID != nil)
            return play.offenseID != club && defended ? 1 : nil
        }
        if self == .deepSafety { return play.offenseID != club && play.pass?.deepSafetyID != nil ? 1 : nil }
        if self == .checkdowns { return play.offenseID != club && play.pass?.outletCoverage != nil ? 1 : nil }
        if self == .onside {
            guard let kick = play.onside, kick.kickingClub == club else { return nil }
            return kick.recoveringClub == club ? 1 : 0
        }
        if self == .turnovers {
            // An interceptor who loses the ball gives it back, so both clubs turn it over on that play.
            let returnFumble = play.kind == .interception && play.contactFumble?.lost == true && play.offenseID != club
            let lost = (play.turnoverLostBy == club ? 1 : 0) + (returnFumble ? 1 : 0)
            return lost > 0 ? lost : nil
        }
        if self == .penalties {
            let offense = play.offenseID == club
            if let foul = play.personalFoul { return foul.onDefense != offense ? 1 : nil }
            return (offense && play.kind == .offensivePenalty) || (!offense && play.kind == .defensivePenalty) ? 1 : nil
        }
        guard play.offenseID == club else { return nil }
        switch self {
        case .passing: return play.kind == .completion ? play.yards : nil
        case .rushing: return [.run,.scramble,.kneel,.fumble].contains(play.kind) && play.carrierID != nil ? play.yards : nil
        case .firstDowns: return play.firstDown || (play.scoringTeam == club && play.points >= 6 &&
            [.run,.scramble,.completion].contains(play.kind)) ? 1 : nil
        case .sacks: return play.kind == .sack ? 1 : nil
        case .pressured: return play.pass?.chartedPressure == true ? 1 : nil
        case .runSupport: return play.runSupportID == nil ? nil : 1
        case .pickups: return play.pass?.pickup == nil ? nil : 1
        case .progressions: return play.pass?.secondRead != nil ? 1 : nil
        case .deep: return play.pass?.target == .downfield ? 1 : nil
        case .points,.penalties,.deepSafety,.checkdowns,.onside,.passesDefended,.turnovers: return nil
        }
    }
}
