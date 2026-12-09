import Foundation

struct ExhibitionFile: Codable, Equatable {
    let year: Int
    let assignment: String

    var headline: String { "\(year) preseason · \(assignment)" }
}

public struct MarketLine: Equatable {
    public let position: Position
    public let name, range: String
    public var player: String { "\(position.rawValue) · \(name)" }
    public var overall: String { "\(range) OVR" }
    public var text: String { "\(player) · \(overall)" }
}

public extension Prospect {
    /// The staff's overall range, separate from any role selected on the board.
    func marketLine(observer: Int) -> MarketLine {
        marketLine(estimate: scoutingEstimate(observer: observer))
    }

    internal func marketLine(estimate: ScoutingEstimate) -> MarketLine {
        MarketLine(position: athlete.position, name: athlete.name, range: "\(estimate.low)–\(estimate.high)")
    }
}

public struct ProScoutingReport {
    let assessment: Int
    public let low, high: Int
    let recentSnaps, exhibitionSnaps, olderSnaps: Int
    let olderYear: Int?
    let practiceWeeks, priorPracticeWeeks: Int
    let exhibitionWork: String?
    let lastSeasonTeammate: Bool
    let matchingSnaps: Int
    /// The club knows his true ratings: last season's roster, its current roster, or its own offseason departure (#239).
    var knowledge: RosterKnowledge?
    var known: Bool { knowledge != nil }
    /// The largest error in this club's read of one individual skill. Zero for a player it knows.
    var skillMargin = 0.0
    /// The weighted evidence behind this read, in snap units. A closer look adds to it for one skill.
    var skillEvidence = 0

    public var range: String { known ? String(assessment) : "\(low)–\(high)" }
    public var gradeLabel: String { known ? "Known OVR" : "Scout range" }

    public var privatePractice: String? {
        Self.practiceNote(current: practiceWeeks, prior: priorPracticeWeeks)
    }

    fileprivate static func practiceNote(current: Int, prior: Int) -> String? {
        var periods: [String] = []
        if current > 0 { periods.append("\(current) wk this season") }
        if prior > 0 { periods.append("\(prior) wk last season") }
        return periods.isEmpty ? nil : "Your practices · " + periods.joined(separator: " · ")
    }

    public var practiceWithLimitedFilm: String? {
        recentSnaps < 100 ? privatePractice : nil
    }

    public var film: String {
        var parts: [String] = []
        switch knowledge {
        case .lastSeason: parts.append("On your roster last season")
        case .current: parts.append("On your roster")
        case .departed: parts.append("Left your roster this offseason")
        case nil: break
        }
        if recentSnaps > 0 { parts.append("\(recentSnaps) recent position snaps") }
        if !known && matchingSnaps > 0 { parts.append("\(matchingSnaps) snaps in your scheme") }
        if let exhibitionWork { parts.append(exhibitionWork) }
        else if exhibitionSnaps > 0 { parts.append("\(exhibitionSnaps) preseason snaps") }
        if let olderYear, recentSnaps < 100 { parts.append("\(olderSnaps) position snaps in \(olderYear)") }
        if parts.isEmpty { parts.append("No position snaps recorded") }
        if let practiceWithLimitedFilm { parts.append(practiceWithLimitedFilm) }
        return parts.joined(separator: " · ")
    }
}

/// Public tape stays fixed for all of the clubs screening the same replacement pool.
struct ProScoutingFilmEvidence {
    let recentSnaps, preseasonSnaps, olderSnaps: Int
    let olderYear, olderAbility: Int?
    let olderWeight: Double
    let weightedOlderSnaps: Int
}

public extension Career {
    /// Spring market comparisons describe players who actually remained active
    /// for two more seasons. No current individual skill grade is inferred here.
    func specialistMarketOutlook(for player: Athlete) -> String? {
        guard market?.phase == .freeAgency, player.age >= 25,
              player.position == .k || player.position == .p else { return nil }
        let previous = latestStatSeason(for: player.id)
        let recent = previous?.year == personnelYear - 1 ? previous?.line : nil
        let attempts = player.position == .k ? recent?.fieldGoalAttempts : recent?.punting?.punts
        guard (attempts ?? 0) > 0 else {
            return player.position == .k ? "No recent field-goal attempts to project from." : "No recent punts to project from."
        }
        if (34...38).contains(player.age) {
            return "Specialists this age usually lose leg strength if they keep playing."
        }
        return player.position == .k ? "No reliable projection for range or accuracy."
                                     : "No reliable projection for distance or placement."
    }

    /// Public exhibition results for a player who has not yet taken a known regular-season snap.
    func exhibitionWorkIfOnlyGameFilm(for player: Athlete) -> String? {
        exhibitionFile(for: player)?.headline
    }

    internal func exhibitionWorkIfOnlyGameFilm(for player: Athlete, history: [PlayerSeason]) -> String? {
        exhibitionFile(for: player, history: history)?.headline
    }

    /// Store a single public assignment when the next offseason clears the camp box scores.
    /// Veterans with regular-season work need no extra archived lines.
    internal mutating func fileExhibitionWorkBeforeRetention() {
        guard preseasonStatistics?.isEmpty == false || lastExhibitionWork?.isEmpty == false else { return }
        let current = currentPersonnel()
        let kept = current.compactMapValues { exhibitionFile(for: $0.player) }
        lastExhibitionWork = kept.isEmpty ? nil : kept
    }

    private func exhibitionFile(for player: Athlete) -> ExhibitionFile? {
        exhibitionFile(for: player, history: priorSeasons(player.id))
    }

    private func exhibitionFile(for player: Athlete, history: @autoclosure () -> [PlayerSeason]) -> ExhibitionFile? {
        let id = player.id
        let live = preseasonStatistics?[id]
        let previous = lastExhibitionWork?[id]
        guard live != nil || previous != nil else { return nil }
        func hasGameWork(_ line: PlayerLine?) -> Bool {
            guard let line else { return false }
            return line.snaps > 0 || line.positionalHeadline(at: player.position) != nil || line.specialTeamsReturnSummary != nil
        }
        guard !hasGameWork(statistics[id]), !hasGameWork(market?.lastSeason[id]),
              !history().contains(where: { hasGameWork($0.line) }) else { return nil }
        guard let phase = market?.phase, [.camp, .season, .review].contains(phase),
              let line = live, line.snaps > 0 else { return previous }
        let atPosition = line.positionSnaps(at: player.position) > 0 ? line.positionalHeadline(at: player.position) : nil
        let assignment = atPosition ?? line.specialTeamsReturnSummary
        guard let assignment else { return previous }
        let season = phase == .camp ? year + 1 : year
        return ExhibitionFile(year: season, assignment: assignment)
    }

    /// Dated assignments from one season. Missing charting in old saves stays unknown.
    func proAssignmentFilm(for player: Athlete) -> String? {
        let facts = proAssignmentFacts(for: player)
        return facts.isEmpty ? nil : facts.joined(separator: "\n")
    }

    internal func proAssignmentFacts(for player: Athlete) -> [String] {
        func fact(_ line: PlayerLine?, year: Int) -> [String]? {
            guard let line else { return nil }
            let positionWork = line.positionSnaps(at: player.position)
            let returns = line.returnBreakdown
            let kick = returns?.kickoffs ?? ReturnLine()
            let punt = returns?.punts ?? ReturnLine()
            let returnFact = kick.attempts >= punt.attempts ? kick.summary("Kick returns") : punt.summary("Punt returns")
            // On a return specialist's tape, the ball in his hands is often his best-documented job.
            // Interception returns never establish a kicking-game role.
            let primary = line.proAssignment(at: player.position)
            let best = kick.attempts + punt.attempts > positionWork ? returnFact : (primary ?? returnFact)
            guard let best else { return nil }
            let headline = "\(year) film · \(best)"
            return [headline] + line.supplementalMarketReturns(at: player.position).map { "\(year) · \($0)" }
        }
        if let current = fact(statistics[player.id], year: year) { return current }
        if let previous = fact(market?.lastSeason[player.id], year: personnelYear - 1) { return previous }
        for season in priorSeasons(player.id).reversed() where season.position == nil || season.position == player.position {
            if let observed = fact(season.line, year: season.year) { return observed }
        }
        return []
    }

    func proScoutingReport(for player: Athlete, observer: Int) -> ProScoutingReport {
        proScoutingReport(for: player, observer: observer, quality: proScoutQuality(for: player.position, club: observer))
    }

    internal func proScoutingReport(for player: Athlete, observer: Int?, quality: Int) -> ProScoutingReport {
        let knowledge = observer.flatMap { rosterKnowledge(of: player.id, club: $0) }
        return scoutingReport(for: player, observer: observer, quality: quality, knowledge: knowledge,
                              exhibitionWork: exhibitionWorkIfOnlyGameFilm(for: player))
    }

    /// The staff's own practice note, with the same position-snap cutoff as the full report.
    func scoutingPracticeNote(for player: Athlete, observer: Int, limitedFilmOnly: Bool) -> String? {
        if limitedFilmOnly && recentScoutingSnaps(for: player) >= 100 { return nil }
        let weeks = scoutingPracticeWeeks(for: player.id, observer: observer)
        return ProScoutingReport.practiceNote(current: weeks.current, prior: weeks.prior)
    }

    private func scoutingPracticeWeeks(for player: Int, observer: Int?) -> (current: Int, prior: Int) {
        let current = observer.flatMap { market?.trainingThisSeason?.healthyWeeksByClub?[$0]?[player] } ?? 0
        let prior = observer.flatMap { market?.lastTrainingSeason?.healthyWeeksByClub?[$0]?[player] } ?? 0
        return (current, prior)
    }

    private func recentScoutingSnaps(for player: Athlete) -> Int {
        (statistics[player.id]?.positionSnaps(at: player.position) ?? 0) +
        (market?.lastSeason[player.id]?.positionSnaps(at: player.position) ?? 0)
    }

    internal func proScoutingFilm(for player: Athlete) -> ProScoutingFilmEvidence {
        let recent = recentScoutingSnaps(for: player)
        let preseason = preseasonStatistics?[player.id]?.positionSnaps(at: player.position) ?? 0
        let previousYear = personnelYear - 1
        var older: PlayerSeason?
        var olderSnaps = 0, olderWeight = 0.0, totalOlderWeight = 0.0
        for season in priorSeasons(player.id) where season.year < previousYear {
            guard season.position == nil || season.position == player.position else { continue }
            let snaps = season.line.positionSnaps(at: player.position)
            guard snaps > 0 else { continue }
            // A full season of old film still leaves a question about today's player.
            // Cap its influence by age; multiple years on the same role cannot erase the layoff.
            let age = Double(previousYear - season.year)
            let weight = Double(snaps) / (1 + Double(snaps) * age / 160)
            totalOlderWeight += weight
            if weight > olderWeight {
                older = season
                olderSnaps = snaps
                olderWeight = weight
            }
        }
        // Several seasons corroborate the strongest old tape, with diminishing returns after a layoff.
        let otherSeasons = totalOlderWeight - olderWeight
        let corroboration = 96 * otherSeasons / (96 + otherSeasons)
        return ProScoutingFilmEvidence(recentSnaps: recent, preseasonSnaps: preseason, olderSnaps: olderSnaps,
                                       olderYear: older?.year, olderAbility: older?.abilityOnFilm,
                                       olderWeight: olderWeight, weightedOlderSnaps: Int((olderWeight + corroboration).rounded()))
    }

    private func scoutingReport(for player: Athlete, observer: Int?, quality: Int, knowledge: RosterKnowledge?,
                                exhibitionWork: String? = nil, film: ProScoutingFilmEvidence? = nil) -> ProScoutingReport {
        let film = film ?? proScoutingFilm(for: player)
        let (practice, priorPractice) = scoutingPracticeWeeks(for: player.id, observer: observer)
        // Repeated work in the same coaching environment offers less evidence than playing full games.
        // Last year's practice predates the latest development review and receives half the weight.
        let privateWeight = min(96, practice * 8 + priorPractice * 4)
        let currentWeight = film.recentSnaps + film.preseasonSnaps / 2 + privateWeight
        let effective = currentWeight + film.weightedOlderSnaps
        let margin = Evaluation.observationMargin(evidence: effective, scoutQuality: quality)
        var baseline = Double(player.grade)
        var disagreement = 0.0
        if let then = film.olderAbility {
            let share = film.olderWeight / (100 + Double(currentWeight) + film.olderWeight)
            let change = Double(then) - baseline
            baseline += share * change
            disagreement = abs(share * change)
        }
        let known = knowledge != nil
        let matching = known ? 0 : (observer.map { matchingSchemeSnaps(for: player, observer: $0) } ?? 0)
        // Film of the same assignments makes the estimate more precise without changing the player's talent.
        let scale = 1 - 0.40 * Double(matching) / (96 + Double(matching))
        let reading = Evaluation.scoutReading(baseline, player: player.id, observer: observer ?? Evaluation.independentObserver, margin: margin * scale)
        let estimate = known ? player.grade : Int(reading.rounded())
        let baseRadius = max(1, Int((0.85 * margin + disagreement).rounded()))
        let radius = max(1, Int((Double(baseRadius) * scoutingRangeScale(for: observer)).rounded()))
        let lower = max(30, estimate - radius), upper = min(99, estimate + radius)
        let span = max(1, Int((Double(upper - lower) * scale).rounded()))
        let below = span / 2 + (span % 2 == 1 && reading < Double(estimate) ? 1 : 0)
        let low = known ? estimate : min(upper - span, max(lower, estimate - below))
        return ProScoutingReport(assessment: estimate, low: low, high: known ? estimate : low + span,
                                 recentSnaps: film.recentSnaps, exhibitionSnaps: film.preseasonSnaps,
                                 olderSnaps: film.olderSnaps, olderYear: film.olderYear,
                                 practiceWeeks: practice, priorPracticeWeeks: priorPractice,
                                 exhibitionWork: exhibitionWork,
                                 lastSeasonTeammate: knowledge == .lastSeason, matchingSnaps: matching, knowledge: knowledge,
                                 skillMargin: known ? 0 : margin * scale, skillEvidence: effective)
    }

    func staffGrade(of player: Athlete, for club: Int) -> Int {
        overallRead(of: player, by: club)
    }

    /// One observer's overall read: a club's staff read, or the agent's public read when the observer is nil.
    func overallRead(of player: Athlete, by observer: Int?) -> Int {
        overallRead(of: player, by: observer, film: nil)
    }

    internal func overallRead(of player: Athlete, by observer: Int?, film: ProScoutingFilmEvidence?) -> Int {
        if let observer, rosterKnowledge(of: player.id, club: observer) != nil { return player.grade }
        return unfamiliarPlayerReport(for: player, observer: observer, film: film).assessment
    }

    /// The club's read of each individual skill, from the same evidence as its overall read.
    /// A player the club had on its roster last season is known. A nil observer is the agent's public read.
    func staffSkills(of player: Athlete, for observer: Int?) -> Skills {
        if let observer, rosterKnowledge(of: player.id, club: observer) != nil { return player.skills }
        let report = unfamiliarPlayerReport(for: player, observer: observer)
        return readSkills(of: player, observer: observer, report: report)
    }

    /// Valuation and lineup comparisons use both readings from the same evidence.
    internal func personnelRead(of player: Athlete, by observer: Int?, film: ProScoutingFilmEvidence? = nil) -> (grade: Int, skills: Skills) {
        if let observer, rosterKnowledge(of: player.id, club: observer) != nil { return (player.grade, player.skills) }
        let report = unfamiliarPlayerReport(for: player, observer: observer, film: film)
        return (report.assessment, readSkills(of: player, observer: observer, report: report))
    }

    /// A numerical read needs the snap totals, but does not display the exhibition headline.
    private func unfamiliarPlayerReport(for player: Athlete, observer: Int?, film: ProScoutingFilmEvidence? = nil) -> ProScoutingReport {
        let quality = observer.map { proScoutQuality(for: player.position, club: $0) } ?? 65
        return scoutingReport(for: player, observer: observer, quality: quality, knowledge: nil, film: film)
    }

    private func readSkills(of player: Athlete, observer: Int?, report: ProScoutingReport) -> Skills {
        let narrowed = observer.map { closerLookMargins(for: player, observer: $0, report: report) } ?? [:]
        return Evaluation.skillRead(player, observer: observer ?? Evaluation.independentObserver, margin: report.skillMargin,
                                    narrowed: narrowed)
    }

    /// The club as one observer reads its passers and blockers, for a receiving outlook. A nil observer is the agent.
    internal func passingView(of club: GameClub, for observer: Int?) -> GameClub {
        var seen = club
        for i in seen.players.indices where ReceivingOutlook.supportPositions.contains(seen.players[i].position) {
            seen.players[i].skills = staffSkills(of: seen.players[i], for: observer)
        }
        return seen
    }

    /// A role projection from the observing club's read of each skill.
    func staffRoleEstimate(_ role: PlayerRole, for player: Athlete, baseline: Int, observer: Int) -> Int {
        role.estimate(player, baseline: baseline, read: staffSkills(of: player, for: observer))
    }

    /// How the observing staff expects the player to win a matchup, from its read of his speed and power.
    func matchupStyleNote(for player: Athlete, observer: Int) -> String {
        let read = staffSkills(of: player, for: observer)
        return read.speed > read.power ? "Wins more often with movement than power." : "Leans on strength in individual matchups."
    }

    /// The same evidence gives the same interval on every live professional player file.
    /// Existing callers may still pass their market state.
    /// The position, name and scouted range used to scan a list of possible signings.
    func marketLine(for player: Athlete, observer: Int) -> MarketLine {
        // An overall-only label needs the report's range but none of its film headlines.
        let range = rosterKnowledge(of: player.id, club: observer) != nil
            ? String(player.grade)
            : unfamiliarPlayerReport(for: player, observer: observer).range
        return MarketLine(position: player.position, name: player.name, range: range)
    }

    /// A name with the rating shown on this observer's player card. Statistics and play-by-play use the name alone.
    func nameWithOverall(_ player: Athlete, observer: Int) -> String {
        "\(player.name) · \(marketLine(for: player, observer: observer).overall)"
    }

    /// The observer's overall as one token that a wrapped line never splits: word joiners around the range's
    /// dash and a non-breaking space before "OVR".
    func unbrokenOverall(_ player: Athlete, observer: Int) -> String {
        marketLine(for: player, observer: observer).range.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}") + "\u{00A0}OVR"
    }

    /// `nameWithOverall` for a row that may wrap, such as a matchup line at a large text size.
    func nameWithUnbrokenOverall(_ player: Athlete, observer: Int) -> String {
        "\(player.name) · \(unbrokenOverall(player, observer: observer))"
    }

    /// A player named inside a sentence, with the observer's overall in parentheses: "Omar Kim (81 OVR)".
    func inlineNameWithOverall(_ player: Athlete, observer: Int) -> String {
        "\(player.name) (\(unbrokenOverall(player, observer: observer)))"
    }

    /// A quarterback's rushing rating: the mobility that drives his scrambles, keeps, escapes and read options.
    /// It stays out of his overall (#248). Exact for a player the club knows. Otherwise it is the staff's read of his
    /// speed with that read's own margin, the same margin the club's skill reads carry, shown as a range.
    public func quarterbackRushingRating(of player: Athlete, observer: Int?) -> QuarterbackRushingRead? {
        guard player.position == .qb else { return nil }
        let quality = observer.map { proScoutQuality(for: player.position, club: $0) } ?? 65
        let report = proScoutingReport(for: player, observer: observer, quality: quality)
        let read = readSkills(of: player, observer: observer, report: report).speed
        guard report.skillMargin > 0 else { return QuarterbackRushingRead(low: Int(read.rounded()), high: Int(read.rounded())) }
        let narrowed = observer.map { closerLookMargins(for: player, observer: $0, report: report) } ?? [:]
        let margin = min(report.skillMargin, narrowed[.speed] ?? report.skillMargin) * scoutingRangeScale(for: observer)
        let low = Int(max(25, read - margin).rounded()), high = Int(min(99, read + margin).rounded())
        return QuarterbackRushingRead(low: low, high: max(low, high))
    }

    func displayedProGrade(_ player: Athlete, observer: Int, onMarket _: Bool = false) -> (grade: String, label: String) {
        let report = proScoutingReport(for: player, observer: observer)
        return (report.range, report.gradeLabel)
    }
}

extension PlayerLine {
    // A recurring return job can matter alongside limited film at the player's listed position.
    // The primary assignment above still determines the first line.
    func supplementalMarketReturns(at position: Position) -> [String] {
        guard let split = returnBreakdown, let teams = specialSnaps else { return [] }
        let positionWork = positionSnaps(at: position)
        let attempts = split.kickoffs.attempts + split.punts.attempts
        guard teams > positionWork, attempts > 1, attempts <= positionWork,
              attempts > chartedReturnerScrimmageWork(at: position),
              proAssignment(at: position) != nil else { return [] }
        return [split.kickAndPuntFacts.joined(separator: " · ")]
    }

    func specialTeamsFile(at position: Position, market: Bool) -> String? {
        guard let snaps = specialSnaps, snaps > 0 else { return nil }
        let returns = returnBreakdown?.kickAndPuntFacts ?? []
        let stops = puntStops ?? 0
        guard !returns.isEmpty else {
            return "Special teams · \(snaps) snaps · \(stops) punt coverage stops under 10 yards"
        }
        var facts = ["Special teams", "\(snaps) snaps"]
        if !market || supplementalMarketReturns(at: position).isEmpty { facts += returns }
        if stops > 0 {
            facts.append("\(stops) punt coverage \(stops == 1 ? "stop" : "stops") under 10 yards")
        }
        return facts.joined(separator: " · ")
    }
}

private extension PlayerLine {
    func chartedReturnerScrimmageWork(at position: Position) -> Int {
        let assignments = film?.assignments
        switch position {
        case .wr, .rb:
            let reads = (film?.firstReads ?? 0) + (assignments?.secondRoutes?.reads ?? 0)
            // A target can be the same play as a charted read.
            return rushes + max(targets, reads) + (assignments?.pickups?.sets ?? 0)
        case .cb, .s:
            let reads = (film?.coverageReads ?? 0) + (assignments?.secondCoverage?.reads ?? 0)
                        + (assignments?.checkdowns?.targets ?? 0)
            let tackles = recordedTackles.map { $0.solo + $0.withAssist + $0.assists } ?? 0
            return max(reads, tackles)
        default:
            return positionSnaps(at: position)
        }
    }

    func proAssignment(at position: Position) -> String? {
        switch position {
        case .wr, .te:
            guard let depth = film?.receivingDepth, depth.targets > 0 else { return nil }
            return depth.deepTargets == 0 ? "No deep targets on \(depth.targets) charted \(depth.targets == 1 ? "throw" : "throws")"
                : "\(depth.deepCatches)/\(depth.deepTargets) on targets of 20+ air yards"
        case .qb:
            guard let reads = film?.quarterbackReads, reads.deep + reads.short > 0 else { return nil }
            return "\(reads.deep) deep first reads · pressured on \(reads.deepPressures)"
        case .c, .og, .ot:
            guard let protection = protectionHeadline else { return nil }
            return protection
        case .rb:
            guard let pickups = film?.assignments?.pickups, pickups.sets > 0 else { return nil }
            return "Made contact on \(pickups.contacts)/\(pickups.sets) pass pickups"
        case .edge, .dt:
            guard let rushes = film?.rushOpportunities, rushes > 0 else { return nil }
            return "\(pressures) pressures on \(rushes) rushes"
        case .lb, .cb, .s:
            return film?.firstReadWindowSummary
        case .k:
            guard fieldGoalAttempts > 0 else { return nil }
            return "\(fieldGoals)/\(fieldGoalAttempts) field goals"
        case .p:
            guard let punting, punting.punts > 0 else { return nil }
            return "\(punting.insideTwenty) inside the 20 on \(punting.punts) punts"
        }
    }
}

/// A quarterback's rushing as one club reads it: one number when the club knows him, otherwise a range.
public struct QuarterbackRushingRead: Equatable {
    public let low, high: Int
    public var text: String { low == high ? String(low) : "\(low)–\(high)" }
}
