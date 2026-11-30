import Foundation

enum ReceiverAlignment {
    case outside, slot, attached

    init?(slot: Int, assignment: Position) {
        guard [.wr, .te].contains(assignment), (7...10).contains(slot) else { return nil }
        self = assignment == .te ? .attached : (slot < 9 ? .outside : .slot)
    }
}

extension Formation {
    func routeAlignment(for receiver: Athlete) -> ReceiverAlignment? {
        guard [.wr, .te].contains(receiver.position),
              let slot = offense.firstIndex(where: { $0.id == receiver.id }) else { return nil }
        return ReceiverAlignment(slot: slot, assignment: personnel.offenseSlots[slot])
    }
}

struct RouteSupport {
    let defender: Athlete
    let acrossField: Bool
}

struct RouteSupportAssignments {
    let short, deep, secondAfterShort, secondAfterDeep: RouteSupport?
}

extension Formation {
    func supportBehindRoutes(duties: CoverageDuties, second: SecondRoute, boxSafety: Bool, rushing: Int?) -> RouteSupportAssignments {
        func safety(for receiver: Athlete, coveredBy defender: Athlete, carrying firstRoute: Int? = nil) -> RouteSupport? {
            let left = offense[7].id == receiver.id || offense[9].id == receiver.id
            let near = left ? 9 : 10
            for index in [near, left ? 10 : 9] {
                let player = defense[index]
                if boxSafety && index == 9 { continue }
                if player.id == defender.id || player.id == rushing || player.id == firstRoute || player.id == duties.rotatingID { continue }
                if player.id == duties.short.id || player.id == duties.outlet.id || player.id == second.defender.id { continue }
                return RouteSupport(defender: player, acrossField: index != near)
            }
            return nil
        }
        return RouteSupportAssignments(short: safety(for: target, coveredBy: duties.short), deep: safety(for: target, coveredBy: duties.deep),
                                       secondAfterShort: safety(for: second.receiver, coveredBy: second.defender, carrying: duties.short.id),
                                       secondAfterDeep: safety(for: second.receiver, coveredBy: second.defender, carrying: duties.deep.id))
    }
}

enum FieldCatchPoint {
    static func defenderInReach(receiver: Athlete, defender: Athlete, support: RouteSupport?, shell: Coverage,
                                alignment: ReceiverAlignment?, air: Int, goal: Int, vertical: Bool,
                                lead: Double, seed: UInt64) -> Athlete? {
        guard air >= 10, air < goal, receiver.position == .wr || receiver.position == .te else { return nil }
        let depth = Double(air)
        // Start from the first defender’s leverage at release. The relative speed and the
        // defender’s view of the ball determine whether that window widens during the throw.
        let initialScale = air < 20 ? 1.80 : max(1.20, 1.55 - (depth - 20) * 0.020)
        let initial = min(12, max(0.45, initialScale * exp(1.95 * lead)))
        let flight = min(2.6, 0.30 + depth / 26)
        var phase = RandomSource(seed: seed ^ 0x7c5bc33da152e117)
        var facing = defender.position == .s ? 0.65 : (shell == .press ? 0.30 : 0.52)
        facing += min(0.15, max(-0.15, (defender.skills.awareness - receiver.skills.technique) * 0.006))
            - min(0.16, max(-0.08, lead * 0.18))
        var change = 0.55 + (receiver.skills.speed - defender.skills.speed) * 0.034 + (lead > 0.40 ? 0.20 : 0)
        if !vertical {
            // On a stop, in or out, the defender must read the receiver's plant and mirror the cut.
            facing = 0.48 + (defender.skills.awareness - receiver.skills.technique) * 0.006
            change = 0.72 + (receiver.skills.technique - defender.skills.technique) * 0.031
                + (receiver.skills.speed - defender.skills.speed) * 0.012
        }
        if phase.unit() < facing { change -= 1.45 + (defender.skills.awareness - 68) * 0.017 }
        var room = min(15, max(0.15, initial + flight * change))
        var nearest = defender
        if let support, vertical || air >= 20 {
            var path = RandomSource(seed: seed ^ 0x63e5616b9ef67abb)
            let inside = alignment == .slot || alignment == .attached
            // A same-side safety can stay over the seam; a far safety must cross the formation.
            let angle = (support.acrossField ? 4.6 : inside ? 2.3 : 3.0) + 5.2 * path.unit()
            let drive = 1.15 + (support.defender.skills.awareness - 70) * 0.015 + (support.defender.skills.speed - 70) * 0.018
            let helpRoom = max(0.4, angle - flight * drive)
            if helpRoom < room { room = helpRoom; nearest = support.defender }
        }
        return room < 2 ? nearest : nil
    }
}
