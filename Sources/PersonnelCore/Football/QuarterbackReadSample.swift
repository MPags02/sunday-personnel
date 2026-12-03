import Foundation

public extension Tendencies {
    var firstReadPreference: String {
        if vertical > 0.60 { return "Looks downfield first" }
        if vertical < 0.35 { return "Prefers a quick first read" }
        return "Mixes short and downfield first reads"
    }
}

public struct QuarterbackReadSample: Codable, Equatable {
    public private(set) var deep = 0, short = 0
    public private(set) var deepPressures = 0, shortPressures = 0
    public private(set) var attempts = 0

    mutating func record(_ pass: PassEvidence, kind: PlayKind) {
        if pass.lookedDeep {
            deep += 1
            if pass.chartedPressure { deepPressures += 1 }
        } else {
            short += 1
            if pass.chartedPressure { shortPressures += 1 }
        }
        if [.completion, .incompletion, .interception].contains(kind) { attempts += 1 }
    }

    mutating func add(_ other: Self) {
        deep += other.deep
        short += other.short
        deepPressures += other.deepPressures
        shortPressures += other.shortPressures
        attempts += other.attempts
    }

    var oftenPressuredOnDownfieldReads: Bool {
        guard deep >= 20, short >= 20, Double(deep) / Double(deep + short) >= 0.40 else { return false }
        let downfieldRate = Double(deepPressures) / Double(deep)
        let shortRate = Double(shortPressures) / Double(short)
        return downfieldRate >= 0.50 && downfieldRate - shortRate >= 0.15
    }

    public var pressureSummary: String? {
        var reads: [String] = []
        if deep > 0 { reads.append("Downfield \(deepPressures)/\(deep)") }
        if short > 0 { reads.append("Short \(shortPressures)/\(short)") }
        return reads.isEmpty ? nil : "Charted pressures by first read · " + reads.joined(separator: " · ")
    }
}

public extension PlayerLine {
    internal var routeAttempts: Int { attempts - (spikes ?? 0) }

    /// In a partial chart the recorded throws establish a lower bound, even if older attempts lack routes.
    internal var frequentlyThrowsDownfield: Bool? {
        guard routeAttempts >= 30, let film else { return nil }
        if Double(film.deepAttempts) / Double(routeAttempts) > 0.24 { return true }
        return film.quarterbackReads?.attempts == routeAttempts ? false : nil
    }

    var downfieldThrowEvidence: String? {
        guard routeAttempts > 0 else { return nil }
        guard let film else { return "Route film unavailable · \(attempts) total attempts" }
        if film.quarterbackReads?.attempts == routeAttempts {
            let label = routeAttempts == attempts ? "attempts" : "attempts excluding spikes"
            return "Downfield-route throws · \(film.deepAttempts)/\(routeAttempts) \(label)"
        }
        // Earlier saves keep the recorded throws and official attempts but omit the charted denominator.
        let coverage = film.quarterbackReads == nil ? "charted attempt count unavailable" : "partial route chart"
        return "Downfield-route throws recorded · \(film.deepAttempts) · \(attempts) total attempts (\(coverage))"
    }
}
