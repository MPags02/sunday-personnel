import Foundation

/// The two blocking families the scrimmage model can resolve. The runner may cut
/// back on either call. His eventual track does not identify the blocking concept.
enum HandoffConcept: String, Codable {
    case wideZone = "Wide zone"
    case downhill = "Downhill"

    static func call(for coach: StaffPlan, in group: Formation, front: ShortYardageFront?, draw: Double) -> Self {
        let base: Double
        switch coach.offense {
        case .zone: base = 0.45
        case .quick: base = 0.31
        case .spread: base = 0.33
        case .protected: base = 0.16
        }

        let left = group.tackle.id == group.offense[2].id
        // The coach weighs the opposing front through his staff's film read.
        let interior = group.offenseRead(group.defense[left ? 2 : 1])
        let edge = group.edge, edgeRead = group.offenseRead(edge)
        let insideAnchor = (interior.power + interior.technique) / 2
        let edgeContain = (edgeRead.power + edgeRead.speed) / 2
        let blocks = (group.wideZoneBlock - group.downhillBlock + insideAnchor - edgeContain) * 0.006
        let back = group.back
        let runner = (back.skills.speed - back.skills.power) * 0.002 + (back.style.patience - 0.5) * 0.12
        // An edge that plays wide can stretch the track. A pinched short-yardage
        // front closes the middle, which can make the perimeter worth the risk.
        let width = (0.5 - edge.style.vertical) * 0.18
        let short = front.map { ($0.pinched ? 0.10 : -0.12) * $0.alignmentWeight } ?? 0
        let adjusts = 0.55 + 0.70 * (coach.adaptation ?? 0.5)
        let share = min(0.82, max(0.06, base + (blocks + runner + width + short) * adjusts))
        return draw < share ? .wideZone : .downhill
    }
}
