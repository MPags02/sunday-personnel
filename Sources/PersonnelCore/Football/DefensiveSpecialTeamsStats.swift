import Foundation

public struct RunContactLine: Codable, Equatable {
    public var contacts = 0, stops = 0
}

public struct KickScoringLine: Codable, Equatable {
    public var longestFieldGoal: Int?
    public var chartedFieldGoals = 0
    public var extraPointAttempts = 0, extraPoints = 0
    /// Attempts a defender got a hand on. Older lines have none.
    public var blockedFieldGoals: Int?
}

public struct ReturnLine: Codable, Equatable {
    public var attempts = 0, yards = 0, touchdowns = 0

    func summary(_ kind: String) -> String? {
        guard attempts > 0 else { return nil }
        return "\(kind) · \(attempts) for \(yards) yd" + (touchdowns > 0 ? " · \(touchdowns) TD" : "")
    }

    mutating func add(_ other: Self) {
        attempts += other.attempts
        yards += other.yards
        touchdowns += other.touchdowns
    }
}

public struct ReturnBreakdown: Codable, Equatable {
    public var kickoffs = ReturnLine(), punts = ReturnLine()
    public var interceptions = ReturnLine()

    var kickAndPuntFacts: [String] {
        [kickoffs.summary("Kick returns"), punts.summary("Punt returns")].compactMap { $0 }
    }

    mutating func add(_ other: Self) {
        kickoffs.add(other.kickoffs)
        punts.add(other.punts)
        interceptions.add(other.interceptions)
    }
}

extension PlayerLine {
    var passesDefended: Int? {
        if let coverageCharted {
            guard coverageCharted else { return nil }
        } else if interceptionsMade == nil || passBreakups == nil { return nil }
        return (passBreakups ?? 0) + (interceptionsMade ?? 0)
    }

    var specialTeamsReturnSummary: String? {
        guard let count = returns, count > 0 else { return nil }
        guard let split = returnBreakdown else {
            var summary = "All returns · \(count)"
            if let returnYards { summary += " for \(returnYards) yd" }
            if let returnTD, returnTD > 0 { summary += " · \(returnTD) TD" }
            return summary
        }
        var facts = split.kickAndPuntFacts
        let unknown = count - split.kickoffs.attempts - split.punts.attempts - split.interceptions.attempts
        if unknown > 0 {
            var earlier = "\(unknown) earlier \(unknown == 1 ? "return" : "returns") unclassified"
            if let returnYards {
                let yards = returnYards - split.kickoffs.yards - split.punts.yards - split.interceptions.yards
                earlier += " · \(yards) yd"
            }
            if let returnTD {
                let touchdowns = returnTD - split.kickoffs.touchdowns - split.punts.touchdowns - split.interceptions.touchdowns
                if touchdowns > 0 { earlier += " · \(touchdowns) TD" }
            }
            facts.append(earlier)
        }
        return facts.isEmpty ? nil : facts.joined(separator: " · ")
    }

    func defenseOrSpecialTeamsHeadline(at position: Position) -> String? {
        var facts: [String] = []
        switch position {
        case .edge, .dt:
            guard defensiveSacks > 0 || pressures > 0 || positionSnaps(at: position) > 0 else { return nil }
            facts.append("\(defensiveSacks.formatted()) \(defensiveSacks == 1 ? "sack" : "sacks")")
            facts.append("\(pressures) \(pressures == 1 ? "pressure" : "pressures")")
        case .lb, .cb, .s:
            if position == .lb, let stops = runContacts, stops.contacts > 0 {
                facts.append("\(stops.stops)/\(stops.contacts) first-contact stops")
            }
            if let pd = passesDefended {
                facts.append("\(interceptionsMade ?? 0) INT")
                facts.append("\(pd) PD")
            } else {
                let qualifier = coverageCharted == false ? "charted " : ""
                if let picks = interceptionsMade { facts.append("\(picks) \(qualifier)INT") }
                if let breakups = passBreakups { facts.append("\(breakups) \(qualifier)\(breakups == 1 ? "breakup" : "breakups")") }
            }
            if defensiveSacks > 0 { facts.append("\(defensiveSacks.formatted()) \(defensiveSacks == 1 ? "sack" : "sacks")") }
            if facts.isEmpty, takeaways > 0 { facts.append("\(takeaways) \(takeaways == 1 ? "takeaway" : "takeaways")") }
            if facts.isEmpty, let reads = film?.coverageReads, reads > 0 { facts.append("\(reads) coverage reads") }
            if facts.isEmpty, let runs = film?.assignments?.runsFaced, runs > 0 { facts.append("On field for \(runs) runs") }
        case .k:
            if fieldGoalAttempts > 0 { facts.append("\(fieldGoals)/\(fieldGoalAttempts) FG") }
            if let blocked = kickScoring?.blockedFieldGoals, blocked > 0 { facts.append("\(blocked) blocked") }
            if let kicks = kickScoring, let longest = kicks.longestFieldGoal {
                facts.append("\(longest) yd " + (kicks.chartedFieldGoals == fieldGoals ? "long" : "charted long"))
            }
            if let kicks = kickScoring, kicks.extraPointAttempts > 0 { facts.append("\(kicks.extraPoints)/\(kicks.extraPointAttempts) XP") }
        case .p:
            if let punting, punting.punts > 0 { facts.append(punting.summary) }
        default: return nil
        }
        return facts.isEmpty ? nil : facts.joined(separator: " · ")
    }

    mutating func addDefensiveSpecialTeamsStats(_ game: Self) {
        if let sample = game.recordedTackles {
            if recordedTackles == nil { recordedTackles = sample }
            else { recordedTackles?.add(sample) }
        }
        let previousFieldSnaps = max(0, snaps - (specialSnaps ?? 0))
        let newFieldSnaps = max(0, game.snaps - (game.specialSnaps ?? 0))
        if let sample = game.lossTackles {
            if lossTackles == nil { lossTackles = LossTackles(complete: !mayHaveUnchartedLossTackles) }
            lossTackles?.add(sample)
        } else if game.mayHaveUnchartedLossTackles {
            lossTackles?.complete = false
        }
        if let tracked = game.coverageCharted {
            coverageCharted = tracked && (coverageCharted ?? (previousFieldSnaps == 0))
        } else if newFieldSnaps > 0, coverageCharted == true {
            coverageCharted = false
        }
        if let sample = game.interiorRunWork {
            var total = interiorRunWork ?? InteriorRunWork()
            total.shot += sample.shot
            total.square += sample.square
            interiorRunWork = total
        }
        if let work = game.runContacts {
            var total = runContacts ?? RunContactLine()
            total.contacts += work.contacts
            total.stops += work.stops
            runContacts = total
        }
        if let count = game.defensiveTryReturns { defensiveTryReturns = (defensiveTryReturns ?? 0) + count }
        if let kicks = game.kickScoring {
            var total = kickScoring ?? KickScoringLine()
            total.extraPointAttempts += kicks.extraPointAttempts
            total.extraPoints += kicks.extraPoints
            total.chartedFieldGoals += kicks.chartedFieldGoals
            if let longest = kicks.longestFieldGoal { total.longestFieldGoal = max(total.longestFieldGoal ?? 0, longest) }
            if let blocked = kicks.blockedFieldGoals { total.blockedFieldGoals = (total.blockedFieldGoals ?? 0) + blocked }
            kickScoring = total
        }
        if let blocks = game.kickBlocks {
            var total = kickBlocks ?? KickBlockLine()
            total.add(blocks)
            kickBlocks = total
        }
        if let returns = game.returnBreakdown {
            var total = returnBreakdown ?? ReturnBreakdown()
            total.add(returns)
            returnBreakdown = total
        }
    }
}
