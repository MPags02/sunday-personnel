import Foundation

enum TargetAlignment: String, Codable, CaseIterable {
    case outside = "Outside", slot = "Slot", inline = "In-line", backfield = "Backfield", other = "Other"

    init?(_ play: PlayEvent, target: Int) {
        guard let personnel = play.personnel, personnel.offenseSlots.count == play.offensiveUnit.count,
              let index = play.offensiveUnit.firstIndex(of: target) else { return nil }
        let assignment = personnel.offenseSlots[index]
        switch ReceiverAlignment(slot: index, assignment: assignment) {
        case .outside: self = .outside
        case .slot: self = .slot
        case .attached: self = .inline
        case nil:
            if assignment == .rb { self = play.pass?.backReadAlignment == .slot ? .slot : .backfield }
            else { self = .other }
        }
    }
}

private struct ReceivingCount: Codable, Equatable {
    var targets = 0, catches = 0, yards = 0

    mutating func add(_ other: Self) {
        targets += other.targets; catches += other.catches; yards += other.yards
    }

    func row(_ label: String) -> String { "\(label) · \(catches)/\(targets) caught · \(yards) yd" }
}

public struct ReceivingAlignmentTotals: Codable, Equatable {
    private var locations: [TargetAlignment: ReceivingCount] = [:]

    init() {}

    mutating func record(_ alignment: TargetAlignment, caught: Bool, yards: Int) {
        locations[alignment, default: ReceivingCount()].add(ReceivingCount(targets: 1, catches: caught ? 1 : 0,
                                                                          yards: caught ? yards : 0))
    }

    mutating func add(_ other: Self) {
        for (location, counts) in other.locations { locations[location, default: ReceivingCount()].add(counts) }
    }

    func rows(targets: Int, catches: Int, yards: Int) -> [String] {
        var result: [String] = []
        var known = ReceivingCount()
        for location in TargetAlignment.allCases {
            guard let counts = locations[location], counts.targets > 0 else { continue }
            result.append(counts.row(location.rawValue))
            known.add(counts)
        }
        if !result.isEmpty, targets > known.targets {
            let uncharted = ReceivingCount(targets: targets - known.targets, catches: catches - known.catches, yards: yards - known.yards)
            result.append(uncharted.row("Alignment uncharted"))
        }
        return result
    }
}

public extension PlayerLine {
    var receivingAlignmentRows: [String] {
        film?.receivingAlignment?.rows(targets: targets, catches: catches, yards: receivingYards) ?? []
    }
}
