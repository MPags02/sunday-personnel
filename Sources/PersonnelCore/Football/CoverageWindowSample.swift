import Foundation

/// A named first-read defender can be evaluated when the quarterback sees the route before abandoning it.
struct CoverageWindowSample: Codable, Equatable {
    var assignments = 0
    var evaluated = 0
    var covered = 0

    mutating func record(_ pass: PassEvidence, receiver: Int) {
        assignments += 1
        guard pass.screen == nil, pass.routeTime <= pass.decisionTime,
              pass.bracket?.receiverID != receiver else { return }
        evaluated += 1
        if !pass.separated { covered += 1 }
    }

    mutating func add(_ other: Self) {
        assignments += other.assignments
        evaluated += other.evaluated
        covered += other.covered
    }

    func report(role: String, totalAssignments: Int) -> String {
        let result: String
        switch evaluated {
        case 0: result = "No \(role) first read could be graded"
        case 1: result = "One \(role) first read · receiver \(covered == 1 ? "stayed covered" : "came open")"
        default: result = "\(role.capitalized) first reads · \(covered) of \(evaluated) stayed covered"
        }
        return totalAssignments > assignments ? result + " · Some assignments ungraded" : result
    }
}
