import Foundation

/// One receiver's charted role targets, with delivery separated from the catch.
struct CollegeReceivingTape: Codable, Equatable {
    static let neutralCatchRate = 0.82
    var targets = 0, catchable = 0, catches = 0

    var finding: String {
        guard catchable > 0 else { return "No catchable throws · \(targets) targets" }
        return "\(catches)/\(catchable) catchable throws · \(targets) targets"
    }

    static func season(for receiver: Athlete, school: CollegeProgram, routes: Int, roleRoutes: Int, targets: Int)
        -> (totalCatches: Int, role: Self) {
        // Receivers on the same school-year tape share a delivery environment.
        // Keep this pass-location stream independent of the league's future draft classes.
        let program = CollegeProgram.all.firstIndex { $0.name == school.name } ?? 0
        var situation = RandomSource(seed: UInt64(program + 1) &* 7_919 &+ UInt64(receiver.id / 1000) &* 31_337)
        let delivery = 0.70 + situation.unit() * 0.25
        var film = RandomSource(seed: UInt64(receiver.id) &* 71_891 &+ UInt64(routes) &* 1_063)
        let odds = neutralCatchRate / (1 - neutralCatchRate) * exp((receiver.skills.hands - 66) / 24)
        let finish = odds / (1 + odds)
        var chart = Self(), total = 0, remaining = targets
        for route in 0..<routes where remaining > 0 {
            guard film.unit() * Double(routes - route) < Double(remaining) else { continue }
            remaining -= 1
            // Uncharted routes include the downfield work of a possession receiver.
            let inRole = route < roleRoutes
            let arrives = film.unit() < delivery - (inRole ? 0 : 0.08 * receiver.style.vertical)
            let catchDraw = film.unit()
            let caught = arrives && catchDraw < finish
            if caught { total += 1 }
            if inRole {
                chart.targets += 1
                if arrives { chart.catchable += 1 }
                if caught { chart.catches += 1 }
            }
        }
        return (total, chart)
    }
}
