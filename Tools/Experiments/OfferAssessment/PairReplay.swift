import Foundation

private struct Timing: Codable {
    let action: String
    let pair: Int
    let originalNS, preparedNS: UInt64
}

@main
enum PairReplay {
    static var prepared = false

    static func main() throws {
        let seed = UInt64(CommandLine.arguments[1])!
        let age = Int(CommandLine.arguments[2])!
        let repetitions = age == 1 ? 36 : 24
        let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
        var career = Career(seed: seed, id: id)
        let user = career.openings[1]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        var timings: [Timing] = []

        for currentAge in 1...age {
            let observing = currentAge == age
            while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
            func act(_ label: String, _ perform: (inout Career) throws -> Void) throws {
                guard observing else { try perform(&career); return }
                let initial = career
                for pair in 0..<repetitions {
                    try autoreleasepool {
                        let original: (Career, UInt64)
                        let review: (Career, UInt64)
                        if pair.isMultiple(of: 2) {
                            original = try trial(initial, prepared: false, perform: perform)
                            review = try trial(initial, prepared: true, perform: perform)
                        } else {
                            review = try trial(initial, prepared: true, perform: perform)
                            original = try trial(initial, prepared: false, perform: perform)
                        }
                        precondition(original.0 == review.0, "Career diverged on \(label), pair \(pair)")
                        career = original.0
                        timings.append(Timing(action: label, pair: pair,
                                              originalNS: original.1, preparedNS: review.1))
                    }
                }
            }

            try act("Open retention") { try $0.openRetention() }
            try act("Open free agency") { try $0.openFreeAgency() }
            for round in 1...LeagueMarket.springMarketRounds {
                try act("Bidding round \(round)") { try $0.resolveMarketRound() }
            }
            if observing { break }
            try career.beginDraft()
            while career.market?.phase == .draft {
                let draft = career.draft!
                let prospect = draft.board.lazy.filter { $0.teamID == nil }.min {
                    ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
                }!.id
                try autoreleasepool { try career.chooseProspect(prospect) }
            }
            try career.finishPreseason()
            try career.completeCampRoster(for: user)
            try career.startNextSeason()
            FileHandle.standardError.write(Data("Finished season \(currentAge).\n".utf8))
        }
        precondition(timings.count == (2 + LeagueMarket.springMarketRounds) * repetitions)
        let data = try JSONEncoder().encode(timings)
        print(String(decoding: data, as: UTF8.self))
    }

    private static func trial(_ initial: Career, prepared: Bool, perform: (inout Career) throws -> Void) throws -> (Career, UInt64) {
        self.prepared = prepared
        defer { self.prepared = false }
        var career = initial
        let start = DispatchTime.now().uptimeNanoseconds
        try perform(&career)
        return (career, DispatchTime.now().uptimeNanoseconds - start)
    }
}
