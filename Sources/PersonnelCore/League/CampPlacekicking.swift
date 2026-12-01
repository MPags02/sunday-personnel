import Foundation

/// Actual field-goal attempts in this preseason. Regular-season and historical totals
/// retain their existing storage; old camps may have only a fraction of their distances.
struct CampFieldGoals: Codable, Equatable {
    var made: [Int] = []
    var missed: [Int] = []

    var attempts: Int { made.count + missed.count }

    mutating func add(_ other: Self) {
        made += other.made
        missed += other.missed
    }

    // Made fractions by distance across 5,285 regulation FG attempts, NFL 2021–25.
    // Pool the sparse extreme distances. An identical kick has the same comparison for either player.
    private static func expectedMake(from yards: Int) -> Double {
        switch yards {
        case ..<25: return 0.992
        case 25..<30: return 0.973
        case 30..<35: return 0.966
        case 35..<40: return 0.905
        case 40..<45: return 0.832
        case 45..<50: return 0.765
        case 50..<55: return 0.733
        case 55..<60: return 0.635
        default: return 0.441
        }
    }

    var makesAboveExpected: Double {
        Double(made.count) - (made + missed).reduce(0) { $0 + Self.expectedMake(from: $1) }
    }

    var distanceFacts: [String] {
        if attempts <= 4 {
            func distances(_ verb: String, _ sample: [Int]) -> String? {
                guard !sample.isEmpty else { return nil }
                return verb + " " + sample.sorted().map(String.init).joined(separator: ", ") + " yd"
            }
            return [distances("Made", made), distances("Missed", missed)].compactMap { $0 }
        }
        // The two kicker scouting roles use 48 yards as the long-range assignment.
        let longMade = made.filter { $0 >= 48 }.count
        let longAttempts = longMade + missed.filter { $0 >= 48 }.count
        var facts: [String] = []
        if longAttempts < attempts { facts.append("\(made.count - longMade)/\(attempts - longAttempts) inside 48 yd") }
        if longAttempts > 0 { facts.append("\(longMade)/\(longAttempts) from 48+ yd") }
        return facts
    }
}

extension GameRecord {
    var fieldGoalsByKicker: [Int: CampFieldGoals] {
        var results: [Int: CampFieldGoals] = [:]
        for play in events where play.kind == .fieldGoal || play.kind == .missedKick {
            guard let kicker = play.carrierID else { continue }
            let yards = 117 - play.spot
            if play.kind == .fieldGoal { results[kicker, default: CampFieldGoals()].made.append(yards) }
            else { results[kicker, default: CampFieldGoals()].missed.append(yards) }
        }
        return results
    }
}

extension Career {
    /// Earlier saves retain the latest exhibition in full. Recover only those named
    /// attempts and leave earlier, unrecorded distances unknown.
    mutating func restoreCampFieldGoals() {
        guard market?.phase == .camp, let tape = latestGame, tape.final,
              case let .preseason(season, _) = tape.playedFixture, season == year + 1 else { return }
        for (kicker, kicks) in tape.fieldGoalsByKicker {
            guard let line = preseasonStatistics?[kicker], line.campFieldGoals == nil,
                  kicks.made.count <= line.fieldGoals,
                  kicks.missed.count <= line.fieldGoalAttempts - line.fieldGoals else { continue }
            preseasonStatistics?[kicker]?.campFieldGoals = kicks
        }
    }
}

extension PlayerLine {
    /// Twelve neutral attempts temper a three-exhibition sample. Kickoff and holding
    /// appearances establish participation but say nothing about placement accuracy.
    var campPlacekickAdjustment: Double {
        let xpAttempts = kickScoring?.extraPointAttempts ?? 0
        let xpAbove = Double(kickScoring?.extraPoints ?? 0) - Double(xpAttempts) * 0.95
        let sample = Double(campFieldGoals?.attempts ?? 0) + 0.5 * Double(xpAttempts)
        let above = (campFieldGoals?.makesAboveExpected ?? 0) + 0.5 * xpAbove
        return max(-5, min(5, 16 * above / (12 + sample)))
    }

    var campPlacekickSummary: String {
        var facts = [fieldGoalAttempts == 0 ? "No field-goal attempts" : "\(fieldGoals)/\(fieldGoalAttempts) FG"]
        let charted = campFieldGoals?.attempts ?? 0
        if charted > 0 {
            if charted < fieldGoalAttempts { facts.append("Distances for \(charted) of \(fieldGoalAttempts)") }
            facts += campFieldGoals?.distanceFacts ?? []
        } else if fieldGoalAttempts > 0 {
            if let longest = kickScoring?.longestFieldGoal {
                facts.append("\(longest) yd " + (kickScoring?.chartedFieldGoals == fieldGoals ? "long" : "charted long"))
            } else { facts.append("Distances unrecorded") }
        }
        if let xp = kickScoring, xp.extraPointAttempts > 0 { facts.append("\(xp.extraPoints)/\(xp.extraPointAttempts) XP") }
        return facts.joined(separator: " · ")
    }
}
