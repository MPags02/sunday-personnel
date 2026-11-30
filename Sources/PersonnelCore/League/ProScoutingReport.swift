import Foundation

public struct ProScoutingReport {
    let assessment: Int
    public let low, high: Int
    let recentSnaps, exhibitionSnaps, olderSnaps: Int
    let olderYear: Int?

    public var range: String { "\(low)–\(high)" }

    public var film: String {
        var parts: [String] = []
        if recentSnaps > 0 { parts.append("\(recentSnaps) recent position snaps") }
        if exhibitionSnaps > 0 { parts.append("\(exhibitionSnaps) preseason snaps") }
        if let olderYear, recentSnaps < 100 { parts.append("\(olderSnaps) position snaps in \(olderYear)") }
        return parts.isEmpty ? "No pro position snaps on file" : parts.joined(separator: " · ")
    }
}

public extension Career {
    /// One dated assignment on the card. Missing charting in old saves stays unknown.
    func proAssignmentFilm(for player: Athlete) -> String? {
        let priorYear = personnelYear - 1
        let source: (year: Int, line: PlayerLine)
        if let current = statistics[player.id], current.positionSnaps(at: player.position) > 0 {
            source = (year, current)
        } else if let prior = market?.lastSeason[player.id], prior.positionSnaps(at: player.position) > 0 {
            source = (priorYear, prior)
        } else if let season = priorSeasons(player.id).last(where: {
            ($0.position == nil || $0.position == player.position) && $0.line.positionSnaps(at: player.position) > 0
        }) {
            source = (season.year, season.line)
        } else { return nil }
        let line = source.line, fact: String
        switch player.position {
        case .wr, .te:
            guard let depth = line.film?.receivingDepth, depth.targets > 0 else { return nil }
            fact = depth.deepTargets == 0 ? "No deep targets on \(depth.targets) charted throws"
                : "\(depth.deepCatches)/\(depth.deepTargets) on targets of 20+ air yards"
        case .qb:
            guard let reads = line.film?.quarterbackReads, reads.deep + reads.short > 0 else { return nil }
            fact = "\(reads.deep) deep first reads · pressured on \(reads.deepPressures)"
        case .c, .og, .ot:
            guard let protection = line.protectionHeadline else { return nil }
            fact = protection
        case .rb:
            guard let pickups = line.film?.assignments?.pickups, pickups.sets > 0 else { return nil }
            fact = "Made contact on \(pickups.contacts)/\(pickups.sets) pass pickups"
        case .edge, .dt:
            guard let rushes = line.film?.rushOpportunities, rushes > 0 else { return nil }
            fact = "\(line.pressures) pressures on \(rushes) rushes"
        case .lb, .cb, .s:
            guard let reads = line.film?.coverageReads, reads > 0, let open = line.film?.openWindowsAllowed else { return nil }
            fact = "\(open) open windows on \(reads) coverage assignments"
        case .k:
            guard line.fieldGoalAttempts > 0 else { return nil }
            fact = "\(line.fieldGoals)/\(line.fieldGoalAttempts) field goals"
        case .p:
            guard let punting = line.punting, punting.punts > 0 else { return nil }
            fact = "\(punting.insideTwenty) inside the 20 on \(punting.punts) punts"
        }
        return "\(source.year) film · \(fact)"
    }

    func proScoutingReport(for player: Athlete, observer: Int) -> ProScoutingReport {
        proScoutingReport(for: player, observer: observer, quality: proScoutQuality(for: player.position, club: observer))
    }

    internal func proScoutingReport(for player: Athlete, observer: Int, quality: Int) -> ProScoutingReport {
        let recent = (statistics[player.id]?.positionSnaps(at: player.position) ?? 0) +
                     (market?.lastSeason[player.id]?.positionSnaps(at: player.position) ?? 0)
        let preseason = preseasonStatistics?[player.id]?.positionSnaps(at: player.position) ?? 0
        let previousYear = personnelYear - 1
        var older: PlayerSeason?
        var olderSnaps = 0, olderWeight = 0.0
        for season in priorSeasons(player.id) where season.year < previousYear {
            guard season.position == nil || season.position == player.position else { continue }
            let snaps = season.line.positionSnaps(at: player.position)
            guard snaps > 0 else { continue }
            // A full season of old film still leaves a question about today's player.
            // Cap its influence by age; multiple years on the same role cannot erase the layoff.
            let age = Double(previousYear - season.year)
            let weight = Double(snaps) / (1 + Double(snaps) * age / 160)
            if weight > olderWeight {
                older = season
                olderSnaps = snaps
                olderWeight = weight
            }
        }
        let currentWeight = recent + preseason / 2
        let effective = currentWeight + Int(olderWeight.rounded())
        let margin = Evaluation.observationMargin(evidence: effective, scoutQuality: quality)
        var baseline = Double(player.grade)
        var disagreement = 0.0
        if let then = older?.abilityOnFilm {
            let share = olderWeight / (100 + Double(currentWeight) + olderWeight)
            let change = Double(then) - baseline
            baseline += share * change
            disagreement = abs(share * change)
        }
        let estimate = Evaluation.scoutEstimate(baseline, player: player.id, observer: observer, margin: margin)
        let radius = max(1, Int((0.85 * margin + disagreement).rounded()))
        return ProScoutingReport(assessment: estimate, low: max(30, estimate - radius), high: min(99, estimate + radius),
                                 recentSnaps: recent, exhibitionSnaps: preseason, olderSnaps: olderSnaps, olderYear: older?.year)
    }

    /// Bidding and subsequent roster screens share the report even immediately after signing.
    func displayedProGrade(_ player: Athlete, observer: Int, onMarket: Bool = false) -> (grade: String, label: String) {
        let report = proScoutingReport(for: player, observer: observer)
        if onMarket || market?.signings?[player.id] != nil { return (report.range, "Scout range") }
        return (String(report.assessment), "Staff grade")
    }
}
