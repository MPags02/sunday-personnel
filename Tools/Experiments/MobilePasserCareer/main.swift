import Foundation
@testable import PersonnelCore

struct Count: Encodable {
    var drops = 0, pressured = 0, sacks = 0, lost = 0, runs = 0, runYards = 0, deepReads = 0, completed = 0
    var removedSacks = 0, addedSacks = 0, sacksByLoss: [Int: Int] = [:]
    mutating func add(_ p: PassEvidence, relativeTo original: PassEvidence) {
        drops += 1
        if p.lookedDeep { deepReads += 1 }
        if p.pressured { pressured += 1 }
        if p.result == .sacked {
            sacks += 1; lost -= p.yards; sacksByLoss[-p.yards, default: 0] += 1
            if original.result != .sacked { addedSacks += 1 }
        } else if original.result == .sacked { removedSacks += 1 }
        if p.result == .scrambled { runs += 1; runYards += p.yards }
        if p.result == .caught { completed += 1 }
    }
}

/// Build the two actual healthy units and use the original weekly game seed. Verify every play
/// against the ordinary Career.advanceWeek game before using its calls in a counterfactual.
func weeklyCounterfactual(_ initial: Career, focus: Int, oldSpeed: Double, oldPatience: Double, calendar: Int) throws -> [String: Count] {
    var career = initial, totals: [String: Count] = [:], verified = 0
    while career.week <= 18 {
        var before = career
        before.settleWaivers()
        let practice = before.openingPracticeRecruitment ? try before.fillRivalPracticeSquads() : []
        let vacancy = try before.prepareRivalRosters()
        if before.week.isMultiple(of: 2) && before.week <= 9 { before.runTradeDesk() }
        if vacancy || before.dueForUpgradeReview || before.market?.offers.isEmpty == false {
            try before.resolveMarketRound(settlingWaivers: false)
        }
        try before.finishPracticeInvitations(practice)
        if before.week == 9 { before.reviewRivalQuarterbackRooms() }
        before.market?.recordTrainingWeek(year: before.year, clubs: before.clubs)
        before.recordInstructionWeek()
        try career.advanceWeek()
        for fixture in before.schedule where fixture.week == before.week {
            let seed = before.random.next()
            guard fixture.includes(before.userClub!) else { continue }
            let home = before.weeklyPlan(for: fixture.home, against: fixture.away).team
            let away = before.weeklyPlan(for: fixture.away, against: fixture.home).team
            var match = try FootballGame(home: home, away: away, seed: seed)
            var calls: [Int: (PassMatchup, UInt64)] = [:]
            match.observePass = { _, id, look, draw in calls[id] = (look, draw) }
            let book = match.finish()
            guard book.events == career.latestGame?.events else {
                throw NSError(domain: "Week \(before.week) game did not reproduce the filed book", code: fixture.id)
            }
            verified += 1
            for event in book.events {
                guard let evidence = event.pass, let (look, ball) = calls[event.id], look.quarterback.id == focus else { continue }
                let snap = Passing.resolve(look, seed: ball)
                precondition(snap.result == evidence.result && snap.pressured == evidence.pressured && snap.yards == evidence.yards)
                totals["actual filed", default: Count()].add(snap, relativeTo: snap)
                for repetition in 0..<16 {
                    let draw = ball &+ UInt64(repetition) &* 0x9e3779b97f4a7c15
                    let original = Passing.resolve(look, seed: draw)
                    for arm in ["own ratings", "older speed", "older patience", "early outlet", "patient", "short preference", "vertical preference", "age only"] {
                        var test = look
                        switch arm {
                        case "older speed": test.quarterback.skills.speed = oldSpeed
                        case "older patience": test.quarterback.style.patience = oldPatience
                        case "early outlet": test.quarterback.style.patience = 0.22
                        case "patient": test.quarterback.style.patience = 0.85
                        case "short preference": test.quarterback.style.vertical = 0.20
                        case "vertical preference": test.quarterback.style.vertical = 0.85
                        case "age only": test.quarterback.age += 3
                        default: break
                        }
                        let result = Passing.resolve(test, seed: draw)
                        if arm == "age only" { precondition(result == original) }
                        totals[arm, default: Count()].add(result, relativeTo: original)
                    }
                }
            }
        }
    }
    precondition(verified == calendar)
    return totals
}

let args = CommandLine.arguments
let disk = CareerDisk(directory: URL(fileURLWithPath: args[1]))
let career = try disk.load(disk.ids().first!)
let report = try weeklyCounterfactual(career, focus: Int(args[2])!, oldSpeed: Double(args[3])!, oldPatience: Double(args[4])!, calendar: 17)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(report).write(to: URL(fileURLWithPath: args[5]))
