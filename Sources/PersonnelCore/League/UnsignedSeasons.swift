/// One closed regular season a player spent at least partly between teams. Every club can see
/// the weekly free-agent and waiver lists, so these are league facts, not one club's evaluation.
public struct UnsignedSeason: Equatable, Codable {
    public let year, weeksBetweenTeams, weeksObserved: Int
}

/// Weekly attendance kept after the season closes. Saves made before this file have none,
/// so their seasons stay unknown rather than being read as signed or unsigned.
public struct UnsignedSeasonArchive: Equatable, Codable {
    /// Weekly checks recorded in each archived season. A player with a season file who is absent
    /// from that season's records was signed at every check.
    var weeksObserved: [Int: Int] = [:]
    var players: [Int: [UnsignedSeason]] = [:]

    mutating func file(_ attendance: TrainingAttendance) {
        guard attendance.observedWeeks > 0, weeksObserved[attendance.year] == nil else { return }
        weeksObserved[attendance.year] = attendance.observedWeeks
        for (player, weeks) in attendance.unsignedWeeks where weeks > 0 {
            players[player, default: []].append(UnsignedSeason(year: attendance.year, weeksBetweenTeams: weeks,
                                                               weeksObserved: attendance.observedWeeks))
        }
    }
}

/// A year in a player's career file. Years with no club record still appear inside his career span.
public struct CareerYear: Identifiable {
    public let year: Int
    public let season: PlayerSeason?
    /// Facts about the year beyond its game statistics: time between teams, practice squad or injury.
    public let status: String?
    public var id: Int { year }
}

extension Career {
    /// Weekly checks for one regular season, from the archive or the attendance the league still holds.
    func unsignedWeeks(for player: Int, in year: Int) -> (weeks: Int, observed: Int)? {
        if let observed = unsignedSeasons?.weeksObserved[year] {
            return (unsignedSeasons?.players[player]?.first { $0.year == year }?.weeksBetweenTeams ?? 0, observed)
        }
        for attendance in [market?.lastTrainingSeason, market?.trainingThisSeason] {
            if let attendance, attendance.year == year, attendance.observedWeeks > 0 {
                return (attendance.unsignedWeeks[player] ?? 0, attendance.observedWeeks)
            }
        }
        return nil
    }

    static func betweenTeams(_ weeks: Int, of observed: Int) -> String {
        weeks == observed ? "Between teams at all \(observed) weekly \(observed == 1 ? "check" : "checks")"
            : "Between teams at \(weeks) of \(observed) weekly checks"
    }

    /// What the league file establishes about a season beyond its snaps. Nil when it adds nothing.
    public func seasonStatus(_ season: PlayerSeason, player: Int) -> String? {
        let attendance = unsignedWeeks(for: player, in: season.year)
        var parts: [String] = []
        if let attendance, attendance.weeks > 0 {
            parts.append(Self.betweenTeams(attendance.weeks, of: attendance.observed))
            // A staff review can be filed for a player no club signed. It is not a roster season.
            if attendance.weeks == attendance.observed {
                if season.line.snaps == 0, season.development != nil, clubs.indices.contains(season.club) {
                    parts.append("Reviewed by \(clubs[season.club].name) staff")
                }
                return parts.joined(separator: " · ")
            }
        }
        guard season.line.snaps == 0 else { return parts.isEmpty ? nil : parts.joined(separator: " · ") }
        let injured = (medicalArchive.records(for: player) ?? []).contains {
            $0.year == season.year && $0.club == season.club && $0.expectedWeeks > 0
        }
        if season.development?.practiceSquad == true {
            parts.append("Practice squad")
        } else if injured {
            parts.append("Injury on file")
        } else if let attendance, attendance.weeks == 0 {
            parts.append("Signed at all \(attendance.observed) weekly \(attendance.observed == 1 ? "check" : "checks")")
        }
        // Without a weekly file, a season with no snaps stays as the statistics show it.
        guard !parts.isEmpty else { return nil }
        return (parts + ["No game snaps"]).joined(separator: " · ")
    }

    /// The last regular season whose player files are closed.
    var lastFiledSeason: Int { market?.phase.preparesNextSeason == true ? year : year - 1 }

    /// Whether the history link has a recorded season or unsigned attendance to show.
    public func hasCareerYears(for player: Int) -> Bool {
        let archive = historyArchive
        let active = archive.active?[player]
        let hasSeasons = active.map { !$0.isEmpty } ?? (archive.filed[player] != nil)
        return hasSeasons || unsignedSeasons?.players[player]?.isEmpty == false || heldUnsignedYear(for: player) != nil
    }

    /// A save made before the archive still holds the season that closed most recently.
    private func heldUnsignedYear(for player: Int) -> Int? {
        market?.lastTrainingSeason.flatMap { ($0.unsignedWeeks[player] ?? 0) > 0 ? $0.year : nil }
    }

    /// Every year from a player's first record to his last, oldest first. Years with no
    /// season file show the weekly attendance when the league kept it, and are otherwise unknown.
    public func careerYears(for player: Int) -> [CareerYear] {
        let seasons = priorSeasons(player)
        let unsigned = unsignedSeasons?.players[player] ?? []
        let held = heldUnsignedYear(for: player)
        let years = seasons.map(\.year) + unsigned.map(\.year) + [held].compactMap { $0 }
        guard let first = years.min(), let recorded = years.max() else { return [] }
        let last: Int
        if let retired = retirees?.last(where: { $0.id == player }) {
            last = max(recorded, retired.year)
        } else if recorded < lastFiledSeason,
                  playerAffiliation(player).club != nil || market?.freeAgents.contains(where: { $0.id == player }) == true {
            last = lastFiledSeason
        } else {
            last = recorded
        }
        let byYear = Dictionary(seasons.map { ($0.year, $0) }, uniquingKeysWith: { _, latest in latest })
        return (first...last).map { year in
            if let season = byYear[year] {
                return CareerYear(year: year, season: season, status: seasonStatus(season, player: player))
            }
            if let attendance = unsignedWeeks(for: player, in: year), attendance.weeks > 0 {
                return CareerYear(year: year, season: nil, status: Self.betweenTeams(attendance.weeks, of: attendance.observed))
            }
            return CareerYear(year: year, season: nil, status: "No club record")
        }
    }

    /// Text lines for one career year, as the player file shows them.
    public func careerYearLines(_ entry: CareerYear, at position: Position, observer: Int?) -> [String] {
        guard let season = entry.season else { return ["\(entry.year) · " + (entry.status ?? "No club record")] }
        var lines = seasonStatLines(season, at: position)
        // The status follows the statistics headline, so the first two lines keep their established form.
        if let status = entry.status { lines.insert(status, at: min(2, lines.count)) }
        return lines + season.developmentNotes(at: position, observer: observer)
    }
}
