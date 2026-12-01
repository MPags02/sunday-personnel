/// Filed when the player signs. Historical benchmarks persist even if future cohorts are recalibrated.
struct QuarterbackSigningComparison: Codable, Equatable {
    let firstSeason, club: Int
    let benchmark: String

    init?(player: Athlete, firstSeason: Int, club: Int) {
        guard let benchmark = Self.benchmark(for: player) else { return nil }
        self.firstSeason = firstSeason
        self.club = club
        self.benchmark = benchmark
    }

    static func benchmark(for player: Athlete) -> String? {
        guard player.position == .qb, (22...25).contains(player.age) else { return nil }
        return "QBs aged 22–25 · two-year median gain in coverage processing\n0–50 regular-season attempts · +1 point  |  400+ · +4 points"
    }
}

extension LeagueMarket {
    mutating func fileQuarterbackComparison(_ comparison: QuarterbackSigningComparison, playerID: Int) {
        if quarterbackSigningComparisons == nil { quarterbackSigningComparisons = [:] }
        var files = quarterbackSigningComparisons?[playerID] ?? []
        guard !files.contains(where: { $0.firstSeason == comparison.firstSeason && $0.club == comparison.club }) else { return }
        files.append(comparison)
        quarterbackSigningComparisons?[playerID] = files
    }
}

public extension Career {
    func springQuarterbackComparison(for player: Athlete) -> String? {
        guard market?.phase == .freeAgency else { return nil }
        return QuarterbackSigningComparison.benchmark(for: player)
    }

    func quarterbackSigningNotes(for playerID: Int) -> [String] {
        guard let files = market?.quarterbackSigningComparisons?[playerID] else { return [] }
        let seasons = priorSeasons(playerID)
        var precedingBenchmark: String?
        return files.reversed().map { file in
            let last = file.firstSeason + 1
            let years = file.firstSeason...last
            let team = clubs.indices.contains(file.club) ? clubs[file.club].name : "Signing club"
            let title = "\(team) · spring \(file.firstSeason)"
            var attempts = seasons.filter { years.contains($0.year) }.reduce(0) { $0 + $1.line.attempts }
            if years.contains(year), !seasons.contains(where: { $0.year == year }) {
                attempts += statistics[playerID]?.attempts ?? 0
            }
            let result: String
            if year < file.firstSeason {
                result = "Regular season starts in \(file.firstSeason)"
            } else {
                let active = year < last || (year == last && week <= 18 && market?.phase.preparesNextSeason != true)
                result = "\(file.firstSeason)–\(last) · \(attempts) recorded regular-season \(attempts == 1 ? "attempt" : "attempts")" + (active ? " so far" : "")
            }
            let comparison = file.benchmark == precedingBenchmark ? [] : [file.benchmark]
            precedingBenchmark = file.benchmark
            return ([title] + comparison + [result]).joined(separator: "\n")
        }
    }
}
