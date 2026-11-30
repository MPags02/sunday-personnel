import Foundation

extension FilmCounts {
    var firstReadRosterWindow: String? {
        guard let reads = coverageReads, reads > 0 else { return nil }
        let open = openWindowsAllowed ?? 0
        if reads == 1 { return "First read · " + (open == 0 ? "window stayed closed" : "receiver got open") }
        return "First reads · \(open)/\(reads) open"
    }
}

/// Give the roster's first line to recorded work. The season file still owns the full ledger.
struct DefenderProfile {
    let headline: String
    let detail: String?
    private(set) var showsSpecialSnaps = false

    init?(_ line: PlayerLine, at position: Position) {
        guard position == .s || position == .lb else { return nil }
        let teams = line.specialSnaps ?? 0
        let defense = line.positionSnaps(at: position)
        if teams > defense {
            showsSpecialSnaps = true
            headline = "\(teams) special teams \(teams == 1 ? "snap" : "snaps") · \(defense) on defense"
            var specialWork = [line.specialTeamsReturnSummary].compactMap { $0 }
            if let stops = line.puntStops, stops > 0 { specialWork.append("\(stops) punt coverage \(stops == 1 ? "stop" : "stops") under 10 yards") }
            detail = specialWork.isEmpty ? nil : specialWork.joined(separator: "\n")
            return
        }

        let film = line.film
        let reads = film?.coverageReads ?? 0
        let second = film?.assignments?.secondCoverage
        let outlet = film?.assignments?.checkdowns
        // Compare direct involvements. Being on the field for a run does not establish a run stop.
        let coverage = reads + (second?.reads ?? 0) + (outlet?.targets ?? 0)
        let contact = line.runContacts?.contacts ?? 0
        let rush = film?.rushOpportunities ?? 0
        if let run = line.runContacts, contact > 0, contact >= rush,
           contact > coverage || (position == .lb && contact == coverage) {
            headline = "\(run.stops)/\(contact) first-contact stops"
            detail = line.recordedTackles?.defensiveBreakdown.map { "Recorded tackles · " + $0 }
        } else if rush > 0, rush > coverage, rush >= contact {
            headline = "\(rush) charted pass \(rush == 1 ? "rush" : "rushes") · \(line.pressures) \(line.pressures == 1 ? "pressure" : "pressures")"
            detail = line.defensiveSacks > 0 ? "\(line.defensiveSacks.formatted()) \(line.defensiveSacks == 1 ? "sack" : "sacks")" : nil
        } else if coverage > 0 {
            let work: String
            if let first = film?.firstReadRosterWindow, reads >= (second?.reads ?? 0), reads >= (outlet?.targets ?? 0) {
                work = first
            } else if let second, second.reads >= (outlet?.targets ?? 0) {
                work = second.defending
            } else if let outlet {
                work = "Checkdown targets · \(outlet.catches)/\(outlet.targets) caught"
            } else { return nil }
            if let ball = Self.ballProduction(line) {
                headline = ball
                detail = work
            } else {
                headline = work
                detail = nil
            }
        } else if let ball = Self.ballProduction(line) {
            headline = ball
            detail = nil
        } else if line.pressures > 0 || line.defensiveSacks > 0 {
            headline = "\(line.defensiveSacks.formatted()) \(line.defensiveSacks == 1 ? "sack" : "sacks") · \(line.pressures) \(line.pressures == 1 ? "pressure" : "pressures")"
            detail = nil
        } else if let tackles = line.recordedTackles?.defensiveBreakdown {
            headline = "Recorded tackles · " + tackles
            detail = nil
        } else if defense > 0 {
            showsSpecialSnaps = teams > 0
            headline = line.snapSummary(at: position)
            detail = nil
        } else { return nil }
    }

    private static func ballProduction(_ line: PlayerLine) -> String? {
        if let defended = line.passesDefended, defended > 0 {
            return "\(line.interceptionsMade ?? 0) INT · \(defended) PD"
        }
        let chart = line.coverageCharted == false ? "charted " : ""
        var parts: [String] = []
        if let picks = line.interceptionsMade, picks > 0 { parts.append("\(picks) \(chart)INT") }
        if let defended = line.passBreakups, defended > 0 {
            parts.append("\(defended) \(chart)\(defended == 1 ? "breakup" : "breakups")")
        }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        guard line.takeaways > 0 else { return nil }
        return "\(line.takeaways) \(line.takeaways == 1 ? "takeaway" : "takeaways")"
    }
}
