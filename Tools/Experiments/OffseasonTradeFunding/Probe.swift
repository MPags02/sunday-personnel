import Foundation

enum TradeFundingProbe {
    static var useSettlement = true
    static var decisions: [Bool]? = nil
    static var fundingTime: UInt64 = 0

    static func measure(_ check: () -> Bool) -> Bool {
        guard decisions != nil else { return check() }
        let started = DispatchTime.now().uptimeNanoseconds
        let result = check()
        fundingTime += DispatchTime.now().uptimeNanoseconds - started
        decisions?.append(result)
        return result
    }
}

private struct Trial {
    let career: Career
    let decisions: [Bool]
    let actionTime, fundingTime: UInt64
}

private struct Pair: Encodable {
    let age: Int
    let action: String
    let pair: Int
    let checks, passedChecks: Int
    let originalActionNS, previewActionNS, originalFundingNS, previewFundingNS: UInt64
}

@main
struct OffseasonTradeFundingStudy {
    static func main() throws {
        let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
        var career = Career(seed: 64_511, id: id)
        let club = career.openings[1]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        let openingOnly = CommandLine.arguments.contains("--opening-only")
        let lastAge = openingOnly ? 1 : 30
        var pairs: [Pair] = []
        for age in 1...lastAge {
            let observing = age == 1 || age == 30
            let repetitions = openingOnly ? 24 : (age == 30 ? 6 : 4)
            while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
            try career.openRetention()
            if observing {
                career = try compare(career, age: age, action: "Open free agency", repetitions: repetitions, into: &pairs) { try $0.openFreeAgency() }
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
                    career = try compare(career, age: age, action: "Finish draft", repetitions: repetitions, into: &pairs) { try $0.chooseProspect(prospect) }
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
        precondition(pairs.count == (openingOnly ? 48 : 20) &&
                     pairs.contains { $0.age == lastAge && $0.checks > 0 }, "Missing measured offseason checks")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(pairs), as: UTF8.self))
    }

    private static func compare(_ career: Career, age: Int, action: String, repetitions: Int, into pairs: inout [Pair],
                                perform: (inout Career) throws -> Void) throws -> Career {
        var control: Trial?
        for pair in 0..<repetitions {
            let original: Trial, preview: Trial
            if pair.isMultiple(of: 2) {
                original = try trial(career, useSettlement: true, perform)
                preview = try trial(career, useSettlement: false, perform)
            } else {
                preview = try trial(career, useSettlement: false, perform)
                original = try trial(career, useSettlement: true, perform)
            }
            precondition(original.career == preview.career && original.decisions == preview.decisions,
                         "The funding projection changed \(action) at age \(age)")
            if let control {
                precondition(original.career == control.career && original.decisions == control.decisions,
                             "The original trade path did not repeat")
            } else {
                control = original
            }
            pairs.append(Pair(age: age, action: action, pair: pair + 1, checks: original.decisions.count,
                              passedChecks: original.decisions.filter { $0 }.count,
                              originalActionNS: original.actionTime, previewActionNS: preview.actionTime,
                              originalFundingNS: original.fundingTime, previewFundingNS: preview.fundingTime))
        }
        return control!.career
    }

    private static func trial(_ initial: Career, useSettlement: Bool, _ perform: (inout Career) throws -> Void) throws -> Trial {
        var career = initial
        TradeFundingProbe.useSettlement = useSettlement
        TradeFundingProbe.decisions = []
        TradeFundingProbe.fundingTime = 0
        defer {
            TradeFundingProbe.useSettlement = true
            TradeFundingProbe.decisions = nil
        }
        let started = DispatchTime.now().uptimeNanoseconds
        try autoreleasepool { try perform(&career) }
        let elapsed = DispatchTime.now().uptimeNanoseconds - started
        return Trial(career: career, decisions: TradeFundingProbe.decisions!, actionTime: elapsed,
                     fundingTime: TradeFundingProbe.fundingTime)
    }
}
