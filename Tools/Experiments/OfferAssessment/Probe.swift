import Foundation

enum OfferProbe {
    static var observing = false
    static var route: String?
    static var evaluations = 0
    static var receivingFallbacks = 0
    static var startingEvaluations = 0
    static var startingFallbacks = 0
    static var workByRoute: [String: Work] = [:]

    struct Work: Encodable {
        var searches = 0
        var evaluations = 0
        var receivingFallbacks = 0
        var repeatedEvaluations = 0
        var repeatedFallbacks = 0
    }

    static func enter(_ name: String) -> Bool {
        guard observing, route == nil else { return false }
        route = name
        startingEvaluations = evaluations
        startingFallbacks = receivingFallbacks
        return true
    }

    static func leave(_ entered: Bool) {
        guard entered, let route else { return }
        let count = evaluations - startingEvaluations
        let fallbacks = receivingFallbacks - startingFallbacks
        workByRoute[route, default: Work()].searches += 1
        workByRoute[route, default: Work()].evaluations += count
        workByRoute[route, default: Work()].receivingFallbacks += fallbacks
        workByRoute[route, default: Work()].repeatedEvaluations += max(0, count - 1)
        workByRoute[route, default: Work()].repeatedFallbacks += max(0, fallbacks - 1)
        self.route = nil
    }

    static func read(_ action: String, perform: () throws -> Void) rethrows -> Sample {
        precondition(route == nil)
        workByRoute = [:]
        evaluations = 0
        receivingFallbacks = 0
        observing = true
        defer { observing = false }
        let start = DispatchTime.now().uptimeNanoseconds
        try perform()
        return Sample(action: action, elapsedNS: DispatchTime.now().uptimeNanoseconds - start,
                      evaluations: evaluations, receivingFallbacks: receivingFallbacks, routes: workByRoute)
    }

    struct Sample: Encodable {
        let action: String
        let elapsedNS: UInt64
        let evaluations, receivingFallbacks: Int
        let routes: [String: Work]
    }
}

@main
struct OfferAssessmentStudy {
    static func main() throws {
        let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
        var career = Career(seed: 64_511, id: id)
        let club = career.openings[1]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }

        var samples: [OfferProbe.Sample] = []
        samples.append(try OfferProbe.read("Open retention") { try career.openRetention() })
        samples.append(try OfferProbe.read("Open free agency") { try career.openFreeAgency() })
        for round in 1...6 {
            samples.append(try OfferProbe.read("Resolve bidding round \(round)") { try career.resolveMarketRound() })
        }
        samples.append(try OfferProbe.read("Begin draft") { try career.beginDraft() })
        while career.market?.phase == .draft {
            let draft = career.draft!
            let prospect = draft.board.lazy.filter { $0.teamID == nil }.min {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }!.id
            let finalPick = !draft.order.dropFirst(draft.cursor + 1).contains { $0.owner == club }
            if finalPick {
                samples.append(try OfferProbe.read("Finish draft") { try career.chooseProspect(prospect) })
                precondition(career.market?.phase == .camp)
            } else {
                try career.chooseProspect(prospect)
            }
        }
        precondition(samples.contains { $0.routes.values.contains { $0.repeatedEvaluations > 0 } })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        print(String(decoding: try encoder.encode(samples), as: UTF8.self))
    }
}
