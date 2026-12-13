import Foundation

private struct Timing: Codable {
    let action: String
    let nanoseconds: [UInt64]
}

@main
struct OfferAssessmentReplay {
    static func main() throws {
        let arguments = CommandLine.arguments
        if arguments[1] == "--compare" {
            let original = URL(fileURLWithPath: arguments[2])
            let review = URL(fileURLWithPath: arguments[3])
            try compare(in: original, to: review)
            return
        }
        let seed = UInt64(arguments[1])!
        let output = URL(fileURLWithPath: arguments[2])
        let repetitions = Int(arguments[3])!
        precondition(repetitions > 0)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
        var career = Career(seed: seed, id: id)
        let user = career.openings[1]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true

        try directChecks(career, output: output)
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
        var timings: [Timing] = []
        func measure(_ action: String, _ perform: (inout Career) throws -> Void) throws {
            let initial = career
            var warm = initial
            try perform(&warm)
            var nanoseconds: [UInt64] = []
            for _ in 0..<repetitions {
                try autoreleasepool {
                    var trial = initial
                    let started = DispatchTime.now().uptimeNanoseconds
                    try perform(&trial)
                    nanoseconds.append(DispatchTime.now().uptimeNanoseconds - started)
                    career = trial
                }
            }
            let name = String(timings.count) + ".plist"
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            try encoder.encode(career).write(to: output.appendingPathComponent(name))
            timings.append(Timing(action: action, nanoseconds: nanoseconds))
        }

        try measure("Open retention") { try $0.openRetention() }
        try measure("Open free agency") { try $0.openFreeAgency() }
        for round in 1...6 {
            try measure("Bidding round \(round)") { try $0.resolveMarketRound() }
        }
        try measure("Begin draft") { try $0.beginDraft() }
        while career.market?.phase == .draft {
            let draft = career.draft!
            let prospect = draft.board.lazy.filter { $0.teamID == nil }.min {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }!.id
            let finalPick = !draft.order.dropFirst(draft.cursor + 1).contains { $0.owner == user }
            if finalPick {
                try measure("Finish draft") { try $0.chooseProspect(prospect) }
                precondition(career.market?.phase == .camp)
            } else {
                try career.chooseProspect(prospect)
            }
        }
        precondition(timings.count == 10)
        try JSONEncoder().encode(timings).write(to: output.appendingPathComponent("timings.json"))
    }

    private static func compare(in original: URL, to review: URL) throws {
        let timings = try JSONDecoder().decode([Timing].self, from: Data(contentsOf: original.appendingPathComponent("timings.json")))
        let reviewed = try JSONDecoder().decode([Timing].self, from: Data(contentsOf: review.appendingPathComponent("timings.json")))
        precondition(timings.map(\.action) == reviewed.map(\.action))
        let names = ["appeals.json"] + timings.indices.map { "\($0).plist" }
        for name in names {
            try autoreleasepool {
                let left = try Data(contentsOf: original.appendingPathComponent(name))
                let right = try Data(contentsOf: review.appendingPathComponent(name))
                if name == "appeals.json" {
                    precondition(left == right, "An offer appeal component or its receiving outlook changed")
                    let results = try JSONDecoder().decode([[String]].self, from: left)
                    print("Matched \(results.count) offer appeals component by component.")
                } else {
                    let decoder = PropertyListDecoder()
                    let a = try decoder.decode(Career.self, from: left)
                    let b = try decoder.decode(Career.self, from: right)
                    precondition(a == b, "Career changed at checkpoint \(name)")
                }
            }
        }
        print("Matched \(timings.count) spring and draft career checkpoints.")
    }

    private static func directChecks(_ career: Career, output: URL) throws {
        var values: [[String]] = []
        for club in career.clubs.prefix(8) {
            for position: Position in [.qb, .rb, .wr, .te, .lb] {
                let player = club.depth(at: position).first!
                let quote = career.agentEvaluation(of: player, for: club.id)
                for useQuoteReceiving in [false, true] {
                    var value = quote
                    if !useQuoteReceiving { value.receiving = nil }
                    for age in [24, 30, 36] {
                        var athlete = player
                        athlete.age = age
                        for years in [1, 3, 7] {
                            for week in years == 1 ? [1, 10, 18] : [1, 10, 18, 19] {
                                for shape in SalaryShape.allCases {
                                    let offer = try Deal(annual: 3_325, years: years, guaranteed: 731 * years, shape: shape)
                                    let terms = try offer.starting(in: week, guaranteeIsCash: false)
                                    let appeal = Evaluation.assess(terms, for: athlete, club: club, value: value)
                                    let numbers = [appeal.pay, appeal.security, appeal.role, appeal.futureOpportunity,
                                                   appeal.winning, appeal.loyalty, appeal.morale, appeal.total]
                                    values.append(numbers.map { String($0.bitPattern) } + [
                                        appeal.receiving.map { String($0.support.bitPattern) } ?? "",
                                        appeal.receiving?.quarterbacks ?? "", appeal.receiving?.work ?? "",
                                        appeal.receiving.map { String($0.unsettled) } ?? "",
                                    ])
                                }
                            }
                        }
                    }
                }
            }
        }
        precondition(values.count == 7_920)
        try JSONEncoder().encode(values).write(to: output.appendingPathComponent("appeals.json"))
    }
}
