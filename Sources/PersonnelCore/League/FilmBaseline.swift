import Foundation

/// The film a player of a given read is expected to show at one position (#369).
/// Contract film is charted against league references (expected open windows, expected pressures,
/// four yards a carry), so a good player beats them because he is good. The read already says that,
/// so a valuation counts only the film beyond what a player of that read usually shows.
public struct FilmBaseline: Codable, Equatable {
    /// Expected film grade change for a read of 75.
    public var intercept: Double
    /// Expected change for each read point above 75.
    public var slope: Double
    /// Players whose film the fit used.
    public var players: Int

    public func expected(read: Double) -> Double { intercept + slope * (read - 75) }

    /// Weighted least squares of film change on the read, each player weighted by his film sample.
    static func fit(_ samples: [(read: Double, change: Double, weight: Double)]) -> FilmBaseline? {
        let used = samples.filter { $0.weight > 0 }
        let total = used.reduce(0) { $0 + $1.weight }
        // A position needs a real league sample: at least about ten full seasons of film.
        guard used.count >= 20, total >= 10 else { return nil }
        let meanRead = used.reduce(0) { $0 + $1.read * $1.weight } / total
        let meanChange = used.reduce(0) { $0 + $1.change * $1.weight } / total
        var spread = 0.0, shared = 0.0
        for s in used {
            spread += s.weight * (s.read - meanRead) * (s.read - meanRead)
            shared += s.weight * (s.read - meanRead) * (s.change - meanChange)
        }
        guard spread > 0 else { return nil }
        let slope = shared / spread
        return FilmBaseline(intercept: meanChange + slope * (75 - meanRead), slope: slope, players: used.count)
    }
}

public struct FilmBaselines: Codable, Equatable {
    /// Identifies the film the fit came from: a fingerprint of the film on file.
    public var lines: Int
    public var snaps: Int
    /// Keyed by position raw value.
    public var byPosition: [String: FilmBaseline]
}

extension Career {
    private var filmFingerprint: (lines: Int, snaps: Int) {
        var lines = statistics.count, snaps = 0
        for line in statistics.values { snaps &+= line.snaps }
        if let last = market?.lastSeason {
            lines += last.count
            for line in last.values { snaps &+= line.snaps }
        }
        return (lines, snaps)
    }

    /// Fits each position's film against the public read of every player in the league with contract film.
    /// Uses no random draws.
    func computedFilmBaselines() -> FilmBaselines {
        let print = filmFingerprint
        var samples: [Position: [(read: Double, change: Double, weight: Double)]] = [:]
        let shares = clubs.map(\.plan.baseProtectionShare)
        let leagueShare = shares.isEmpty ? 0.4 : shares.reduce(0, +) / Double(shares.count)
        for (_, entry) in currentPersonnel().sorted(by: { $0.key < $1.key }) {
            let player = entry.player
            let film = recentContractFilm(player.id)
            guard film.snaps > 0 || film != PlayerLine() else { continue }
            let share = entry.club >= 0 && entry.club < clubs.count ? clubs[entry.club].plan.baseProtectionShare : leagueShare
            let result = Evaluation.production(player, film: film, protectionShare: share, quarterbackRuns: nil)
            guard result.share > 0 else { continue }
            let read = Double(overallRead(of: player, by: nil))
            samples[player.position, default: []].append((read, result.change, result.share))
        }
        var fits: [String: FilmBaseline] = [:]
        for (position, list) in samples {
            if let fit = FilmBaseline.fit(list) { fits[position.rawValue] = fit }
        }
        return FilmBaselines(lines: print.lines, snaps: print.snaps, byPosition: fits)
    }

    mutating func refreshFilmBaselines() { filmBaselines = computedFilmBaselines() }

    /// Resolve the fit once when several quotes use the same film.
    func currentFilmBaselines() -> FilmBaselines {
        let print = filmFingerprint
        guard print.lines > 0 else { return FilmBaselines(lines: 0, snaps: 0, byPosition: [:]) }
        if let stored = filmBaselines, stored.lines == print.lines, stored.snaps == print.snaps {
            return stored
        }
        return computedFilmBaselines()
    }

    func filmBaseline(for position: Position) -> FilmBaseline? {
        currentFilmBaselines().byPosition[position.rawValue]
    }
}
