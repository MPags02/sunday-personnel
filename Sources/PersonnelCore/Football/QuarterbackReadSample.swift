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
            if pass.pressured { deepPressures += 1 }
        } else {
            short += 1
            if pass.pressured { shortPressures += 1 }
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

    public var pressureSummary: String? {
        var reads: [String] = []
        if deep > 0 { reads.append("Downfield \(deepPressures)/\(deep)") }
        if short > 0 { reads.append("Short \(shortPressures)/\(short)") }
        return reads.isEmpty ? nil : "Charted pressures by first read · " + reads.joined(separator: " · ")
    }
}

public extension PlayerLine {
    var downfieldThrowEvidence: String? {
        guard attempts > 0 else { return nil }
        guard let film else { return "Route film unavailable · \(attempts) total attempts" }
        if film.quarterbackReads?.attempts == attempts {
            return "Downfield-route throws · \(film.deepAttempts)/\(attempts) attempts"
        }
        // Earlier saves keep the recorded throws and official attempts but omit the charted denominator.
        let coverage = film.quarterbackReads == nil ? "charted attempt count unavailable" : "partial route chart"
        return "Downfield-route throws recorded · \(film.deepAttempts) · \(attempts) total attempts (\(coverage))"
    }
}
