import Foundation

public extension PlayerLine {
    func supportingFacts(at position: Position?) -> [String] {
        let lead = position.flatMap { positionalHeadline(at: $0) == nil ? nil : $0 }
        let returnLeads = lead == nil && specialTeamsReturnSummary != nil
        var facts = recordedStatFacts(ledBy: lead, hideReturns: returnLeads)
        if lead == nil && !returnLeads {
            guard !facts.isEmpty else { return [] } // Snap count is the headline.
            facts.removeFirst()
        }
        guard snaps > 0 else { return facts }
        if let lead, [.ot, .og, .c].contains(lead), protectionHeadline == nil {
            if let specialSnaps, specialSnaps > 0 { facts.insert("\(specialSnaps) special teams snaps", at: 0) }
        } else {
            facts.insert(snapSummary(at: position), at: 0)
        }
        return facts
    }
}

extension PlayerLine {
    func recordedStatFacts(ledBy lead: Position?, hideReturns: Bool) -> [String] {
        var facts: [String] = []
        let passer = attempts > 0 || sacksTaken > 0
        let skill = lead == .rb || lead == .wr || lead == .te
        if passer && lead != .qb { facts.append(passingStatLine) }
        if rushes > 0 && !skill && (lead != .qb || passer) {
            // A passing headline already contains any QB rushing touchdowns.
            let rushing = "\(rushes) \(rushes == 1 ? "carry" : "carries") · \(rushYards) rush yd"
            facts.append(lead == .qb ? rushing : "\(rushing) · \(rushTD) rush TD")
        }
        if targets > 0 && !skill { facts.append("\(catches)/\(targets) rec/tgt · \(receivingYards) rec yd · \(receivingTD) rec TD") }
        if let count = defensiveTryReturns, count > 0 {
            facts.append("\(count) defensive two-point \(count == 1 ? "return" : "returns")")
        }
        facts += rushUsageFacts
        if skill && rushes > 0 && targets > 0 && rushTD + receivingTD > 0 {
            facts.append("\(rushTD) rush TD · \(receivingTD) rec TD")
        }
        if let depth = receivingDepthSummary { facts.append("Catches/targets · " + depth) }
        if lead != .ot && lead != .og && lead != .c, let protectionHeadline { facts.append(protectionHeadline) }

        if let tackles = recordedTackles { facts += tackles.facts }
        let front = lead == .dt || lead == .edge
        let coverage = lead == .lb || lead == .cb || lead == .s
        if !front {
            if !coverage && defensiveSacks > 0 { facts.append("\(defensiveSacks.formatted()) defensive \(defensiveSacks == 1 ? "sack" : "sacks")") }
            if pressures > 0 { facts.append("\(pressures) \(pressures == 1 ? "pressure" : "pressures")") }
        }
        if !coverage, let picks = interceptionsMade { facts.append("\(picks) " + (coverageCharted == false ? "charted defensive INT" : "defensive INT")) }
        if let count = passBreakups, !coverage || passesDefended != nil {
            let qualifier = coverageCharted == false ? "charted " : ""
            facts.append("\(count) \(qualifier)pass \(count == 1 ? "breakup" : "breakups")")
        }
        if let run = runContacts, run.contacts > 0, lead != .lb {
            facts.append("\(run.stops)/\(run.contacts) first-contact stops")
        }
        if let takeaway = takeawayFact(coverageLeads: coverage, linebacker: lead == .lb) { facts.append(takeaway) }
        if lead != .k, let kicks = defenseOrSpecialTeamsHeadline(at: .k) { facts.append(kicks) }
        if let punt = punting, punt.punts > 0 {
            if lead != .p { facts.append(punt.summary) }
            facts.append("\(punt.yards) gross punt yd · \(punt.net) net yd")
        }
        if !hideReturns, let returns = specialTeamsReturnSummary { facts.append(returns) }
        if let line = punting, let placement = line.placement, placement.charted > 0 {
            let coverage = placement.charted < line.punts ? " charted" : ""
            let unit = placement.charted == 1 ? "punt" : "punts"
            facts.append("\(placement.outOfBounds) out of bounds on \(placement.charted)\(coverage) \(unit)")
        }
        if let chart = contactFumbles {
            if chart.fumbles > 0 { facts.append("Contact fumbles · \(chart.fumbles) · \(chart.lost) lost") }
            if chart.forced > 0 { facts.append("Forced fumbles on contact · \(chart.forced)") }
            if chart.ownRecoveries + chart.opponentRecoveries > 0 {
                facts.append("Contact fumbles recovered · \(chart.ownRecoveries) own · \(chart.opponentRecoveries) opponent")
            }
        }
        if let handling = puntMuffs {
            if handling.fumbles > 0 { facts.append("Muffed punts · \(handling.fumbles) · \(handling.lost) lost") }
            if handling.ownRecoveries > 0 { facts.append("Loose punts recovered for the receiving team · \(handling.ownRecoveries)") }
            if handling.opponentRecoveries > 0 {
                facts.append("Loose punts recovered in coverage · \(handling.opponentRecoveries)" + (handling.recoveryTD > 0 ? " · \(handling.recoveryTD) TD" : ""))
            }
        }
        if let picks = returnBreakdown?.interceptions.summary("Interception returns") { facts.append(picks) }
        if returns == nil, let returnYards { facts.append("\(returnYards) return yards") }
        if let downed = puntsDowned, downed > 0 { facts.append("\(downed) \(downed == 1 ? "punt" : "punts") downed in coverage") }
        if let stops = puntStops, stops > 0, stops != recordedTackles?.puntReturnStops { facts.append("\(stops) punt coverage \(stops == 1 ? "stop" : "stops") under 10 yards") }
        if let count = onsideRecoveries, count > 0 { facts.append("\(count) onside \(count == 1 ? "recovery" : "recoveries")") }
        if let film {
            let sneaks = rushUsage?.runs[.sneak]?.carries ?? 0
            let alreadyShown = sneaks > 0 && film.assignments?.carries == sneaks && film.assignments?.wideZone == 0
            facts += film.supportingStatFacts(includingCarries: !alreadyShown)
        }
        return facts
    }

    private func takeawayFact(coverageLeads: Bool, linebacker: Bool) -> String? {
        let picks = interceptionsMade ?? 0
        guard takeaways > 0 && takeaways != picks else { return nil }
        if coverageCharted == true, takeaways > picks {
            let recoveries = takeaways - picks
            return "\(recoveries) \(recoveries == 1 ? "fumble recovery" : "fumble recoveries")"
        }
        // A defender with no individual chart can already have total takeaways as the headline.
        let coverageStats = passesDefended != nil || passBreakups != nil || interceptionsMade != nil || defensiveSacks > 0
        let contact = linebacker && (runContacts?.contacts ?? 0) > 0
        if coverageLeads && !coverageStats && !contact { return nil }
        return "\(takeaways) total \(takeaways == 1 ? "takeaway" : "takeaways")"
    }

}

private extension FilmCounts {
    func supportingStatFacts(includingCarries: Bool) -> [String] {
        var facts: [String] = []
        if firstReads > 0 { facts.append("Open on first read · \(wonWindow)/\(firstReads)") }
        if catchableTargets > 0 { facts.append("\(catchableTargets) catchable \(catchableTargets == 1 ? "target" : "targets") · \(drops) \(drops == 1 ? "drop" : "drops")") }
        if deepLooks > 0 || deepAttempts > 0 { facts.append("Downfield looks / throws · \(deepLooks)/\(deepAttempts)") }
        if pressuredDropbacks > 0 { facts.append("\(pressuredDropbacks) pressured \(pressuredDropbacks == 1 ? "dropback" : "dropbacks")") }
        if let summary = quarterbackReads?.pressureSummary { facts.append(summary) }
        if passBlocks > 0 {
            var line = "\(pressuresAllowed) \(pressuresAllowed == 1 ? "pressure" : "pressures") allowed on \(passBlocks) charted pass \(passBlocks == 1 ? "block" : "blocks")"
            if let sample = rushPressureSample, sample.additionalAllowed > 0 { line += " · \(sample.additionalAllowed) after the first threat" }
            if let reference = blockingReference { line += " · " + reference.comparison(over: passBlocks, firstOnly: rushPressureSample != nil) }
            if passBlocks > (rushPressureSample?.passBlocks ?? 0) { line += " · Earlier blocks chart first pressure only" }
            facts.append(line)
        } else if let reference = blockingReference { facts.append("Protection · " + reference.summary) }
        if let rushes = rushOpportunities, rushes > 0 {
            var line = "\(rushes) charted pass rushes"
            if let sample = rushPressureSample, sample.joined > 0 { line += " · \(sample.joined) additional \(sample.joined == 1 ? "pressure" : "pressures")" }
            if let reference = rushingReference { line += " · " + reference.comparison(over: rushes, firstOnly: rushPressureSample != nil) }
            if rushes > (rushPressureSample?.rushes ?? 0) { line += " · Earlier rushes chart first pressure only" }
            facts.append(line)
        } else if let reference = rushingReference { facts.append("Rush · " + reference.summary) }
        if let reads = coverageReads, reads > 0 {
            facts.append("\(openWindowsAllowed ?? 0)/\(reads) first-read windows allowed")
            if let targets = timesTargeted, targets > 0 { facts.append("\(catchesAllowed ?? 0)/\(targets) completions allowed on first-read targets") }
        }
        if let work = assignments {
            facts += work.summary(includingCarries: includingCarries)
            if let timing = work.progressions?.timing, timing.reads > 0 {
                facts.append("\(timing.cleanWindows) clean second-read windows · \(timing.interrupted) cut short on \(timing.reads) charted progressions")
            }
        }
        return facts
    }
}


private extension PressureReference {
    func comparison(over total: Int, firstOnly: Bool) -> String {
        let average = String(format: "%.1f", expected)
        if firstOnly {
            return "\(pressures) first \(pressures == 1 ? "pressure" : "pressures") vs \(average) expected on \(sets) comparable snaps"
        }
        if sets == total { return "\(average) pressures expected" }
        return "\(pressures) recorded vs \(average) expected on \(sets) comparable snaps"
    }
}
