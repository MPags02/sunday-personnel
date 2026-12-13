import Foundation

enum AlternativeProbe {
    static var useRanking = false
    static var decisions: [Int]?
    static var thresholdsTime: UInt64 = 0
    static var quotes = 0

    static func threshold(_ work: () -> Int) -> Int {
        guard decisions != nil else { return work() }
        let start = DispatchTime.now().uptimeNanoseconds
        let grade = work()
        thresholdsTime += DispatchTime.now().uptimeNanoseconds - start
        decisions?.append(grade)
        return grade
    }

    static func quote(_ work: () -> Int) -> Int {
        if decisions != nil { quotes += 1 }
        return work()
    }
}

private struct Trial {
    let career: Career
    let decisions: [Int]
    let quotes: Int
    let actionNS, thresholdNS: UInt64
}

private struct Pair: Encodable {
    let age, number: Int
    let action: String
    let decisions, eagerQuotes, rankedQuotes: Int
    let eagerActionNS, rankedActionNS, eagerThresholdNS, rankedThresholdNS: UInt64
}

private struct WeekRepeat: Encodable {
    let block: Int
    let eagerOutside: Bool
    let decisions, eagerQuotes, rankedQuotes: Int
    let eagerActionNS, rankedActionNS, eagerThresholdNS, rankedThresholdNS: [UInt64]
}

@main
struct RankedTradeAlternativesStudy {
    static func main() throws {
        let lastAge = CommandLine.arguments.contains("--opening-only") ? 1 : 30
        let weekOnly = CommandLine.arguments.contains("--week-only")
        let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
        var career = Career(seed: 64_511, id: id)
        let club = career.openings[1]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        var pairs: [Pair] = []
        for age in 1...lastAge {
            let observing = age == lastAge
            let repetitions = lastAge == 1 ? 24 : 12
            while !career.seasonEnded {
                if weekOnly && observing && career.week == 8 {
                    try repeatWeek(career)
                    return
                }
                if observing && career.week == 8 {
                    career = try compare(career, age: age, action: "Advance week 8", repetitions: repetitions, into: &pairs) {
                        try $0.advanceWeek()
                    }
                } else {
                    try autoreleasepool { try career.advanceWeek() }
                }
            }
            try career.openRetention()
            if observing {
                career = try compare(career, age: age, action: "Open free agency", repetitions: repetitions, into: &pairs) {
                    try $0.openFreeAgency()
                }
            } else {
                try career.openFreeAgency()
            }
            for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
            try career.beginDraft()
            while career.market?.phase == .draft {
                let draft = career.draft!
                let prospect = draft.board.lazy.filter { $0.teamID == nil }.min {
                    ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
                }!.id
                let finalPick = !draft.order.dropFirst(draft.cursor + 1).contains { $0.owner == club }
                if observing && finalPick {
                    career = try compare(career, age: age, action: "Finish draft", repetitions: repetitions, into: &pairs) {
                        try $0.chooseProspect(prospect)
                    }
                    precondition(career.market?.phase == .camp)
                } else {
                    try autoreleasepool { try career.chooseProspect(prospect) }
                }
                precondition(career.market?.phase != .draft || career.draft?.cursor != draft.cursor)
            }
            FileHandle.standardError.write(Data("Finished draft at age \(age).\n".utf8))
            if age == lastAge { break }
            try career.finishPreseason()
            try career.completeCampRoster(for: club)
            try career.startNextSeason()
        }
        precondition(pairs.count == (lastAge == 1 ? 72 : 36) &&
                     pairs.contains { $0.decisions > 0 && $0.eagerQuotes > 0 }, "No live alternative-price comparisons")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(pairs), as: UTF8.self))
    }

    private static func repeatWeek(_ initial: Career) throws {
        var baseline: Trial?
        var rows: [WeekRepeat] = []
        for block in 0..<24 {
            let eagerOutside = block.isMultiple(of: 2)
            let order = [!eagerOutside, eagerOutside, eagerOutside, !eagerOutside]
            var eager: [Trial] = [], ranked: [Trial] = []
            for useRanking in order {
                let sample = try trial(initial, useRanking: useRanking) { try $0.advanceWeek() }
                if let baseline {
                    precondition(sample.career == baseline.career && sample.decisions == baseline.decisions,
                                 "The week or its trade thresholds changed")
                } else {
                    baseline = sample
                }
                if useRanking { ranked.append(sample) } else { eager.append(sample) }
            }
            precondition(eager[0].quotes == eager[1].quotes && ranked[0].quotes == ranked[1].quotes)
            precondition(eager[0].quotes > ranked[0].quotes && ranked[0].decisions.count > 0)
            rows.append(.init(block: block + 1, eagerOutside: eagerOutside, decisions: eager[0].decisions.count,
                              eagerQuotes: eager[0].quotes, rankedQuotes: ranked[0].quotes,
                              eagerActionNS: eager.map(\.actionNS), rankedActionNS: ranked.map(\.actionNS),
                              eagerThresholdNS: eager.map(\.thresholdNS), rankedThresholdNS: ranked.map(\.thresholdNS)))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(rows), as: UTF8.self))
    }

    private static func compare(_ career: Career, age: Int, action: String, repetitions: Int, into pairs: inout [Pair],
                                perform: (inout Career) throws -> Void) throws -> Career {
        var control: Trial?
        for pair in 0..<repetitions {
            let eager: Trial, ranked: Trial
            if pair.isMultiple(of: 2) {
                eager = try trial(career, useRanking: false, perform)
                ranked = try trial(career, useRanking: true, perform)
            } else {
                ranked = try trial(career, useRanking: true, perform)
                eager = try trial(career, useRanking: false, perform)
            }
            precondition(eager.career == ranked.career && eager.decisions == ranked.decisions,
                         "Trade alternative changed \(action) at age \(age)")
            if let control {
                precondition(eager.career == control.career && eager.decisions == control.decisions && eager.quotes == control.quotes,
                             "The original trade path did not repeat")
            } else {
                control = eager
            }
            precondition(ranked.quotes <= eager.quotes)
            pairs.append(Pair(age: age, number: pair + 1, action: action, decisions: eager.decisions.count,
                              eagerQuotes: eager.quotes, rankedQuotes: ranked.quotes,
                              eagerActionNS: eager.actionNS, rankedActionNS: ranked.actionNS,
                              eagerThresholdNS: eager.thresholdNS, rankedThresholdNS: ranked.thresholdNS))
        }
        return control!.career
    }

    private static func trial(_ initial: Career, useRanking: Bool, _ perform: (inout Career) throws -> Void) throws -> Trial {
        var career = initial
        AlternativeProbe.useRanking = useRanking
        AlternativeProbe.decisions = []
        AlternativeProbe.thresholdsTime = 0
        AlternativeProbe.quotes = 0
        defer {
            AlternativeProbe.useRanking = false
            AlternativeProbe.decisions = nil
        }
        let start = DispatchTime.now().uptimeNanoseconds
        try autoreleasepool { try perform(&career) }
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        return Trial(career: career, decisions: AlternativeProbe.decisions!, quotes: AlternativeProbe.quotes,
                     actionNS: elapsed, thresholdNS: AlternativeProbe.thresholdsTime)
    }
}
