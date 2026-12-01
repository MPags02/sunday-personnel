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
        guard let slot = offense.firstIndex(where: { $0.id == receiver.id }) else { return nil }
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
    func supportBehindRoutes(duties: CoverageDuties, second: SecondRoute, boxSafety: Bool, rushing: Int?,
                             bracket: ReceiverBracket? = nil) -> RouteSupportAssignments {
        func safety(for receiver: Athlete, coveredBy defender: Athlete, carrying firstRoute: Int? = nil) -> RouteSupport? {
            if let bracket, bracket.receiver.id == receiver.id {
                return RouteSupport(defender: bracket.safety, acrossField: false)
            }
            let left = offense[7].id == receiver.id || offense[9].id == receiver.id
            let near = left ? 9 : 10
            for index in [near, left ? 10 : 9] {
                let player = defense[index]
                if player.id == bracket?.safety.id && receiver.id != bracket?.receiver.id { continue }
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
    struct Arrival {
        let defender: Athlete
        let distance: Double
        let markerTrackedBall: Bool
        let position: RouteCatchRun.MarkerPosition

        func relativeToBall(short: Double, across: Double) -> Self {
            let forward = position.forward + short, lateral = position.lateral - across
            return Self(defender: defender, distance: hypot(forward, lateral), markerTrackedBall: markerTrackedBall,
                        position: .init(forward: forward, lateral: lateral, motion: position.motion))
        }
    }

    static func arrival(receiver: Athlete, defender: Athlete, support: RouteSupport?, shell: Coverage,
                                alignment: ReceiverAlignment?, air: Int, goal: Int, vertical: Bool,
                                lead: Double, releaseTime: Double, travel: Double, seed: UInt64,
                                bracket: ReceiverBracket? = nil) -> Arrival? {
        let bracketed = bracket?.receiver.id == receiver.id
        guard bracketed || (air >= 6 && air < goal && (receiver.position == .wr || receiver.position == .te)) else { return nil }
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
        let sawFlight = phase.unit() < facing
        if sawFlight { change -= 1.45 + (defender.skills.awareness - 68) * 0.017 }
        var room = min(15, max(0.15, initial + flight * change))
        var nearest = defender
        if let support {
            var path = RandomSource(seed: seed ^ 0x63e5616b9ef67abb)
            let inside = alignment == .slot || alignment == .attached
            let helper = support.defender
            let helpRoom: Double
            if bracketed, let bracket, bracket.safety.id == helper.id {
                helpRoom = bracket.distanceToRoute(airYards: air, release: releaseTime, flight: travel, seed: seed)
            } else if vertical || air >= 20 {
                let angle = (support.acrossField ? 4.6 : inside ? 2.3 : 3.0) + 5.2 * path.unit()
                let drive = 1.15 + (helper.skills.awareness - 70) * 0.015 + (helper.skills.speed - 70) * 0.018
                helpRoom = max(0.4, angle - flight * drive)
            } else {
                // An available safety must see the break and actually drive from his landmark.
                let startingDepth = (shell == .press ? 10.5 : 7.5) + path.unit() * 8.5
                let dropSpeed = 0.35 + 4 * path.unit()
                let drop = max(0, releaseTime - 0.35) * dropSpeed
                let landmark = startingDepth + drop
                let width = support.acrossField ? 11.5 + path.unit() * 12
                    : (inside ? 0.6 + path.unit() * 14 : 1.3 + path.unit() * 21)
                let reaction = max(0.14, 0.29 - (helper.skills.awareness - 68) * 0.004)
                let gap = hypot(width, landmark - depth)
                // A safety carrying another route may still be drifting across or away from
                // this spot. He must turn and build speed before he can close the window.
                let lateralSpeed = (path.unit() - 0.5) * 8
                let toward = (dropSpeed * (depth - landmark) + lateralSpeed * width) / max(0.1, gap)
                let driving = max(0, travel - reaction)
                let acceleration = 5.2 + (helper.skills.speed - 68) * 0.030
                let topSpeed = 7.7 + (helper.skills.speed - 68) * 0.045
                let accelerating = min(driving, max(0, topSpeed - toward) / acceleration)
                let closed = toward * (travel - driving + accelerating) + 0.5 * acceleration * accelerating * accelerating
                    + topSpeed * (driving - accelerating)
                helpRoom = max(0.35, gap - closed)
            }
            if helpRoom < room { room = helpRoom; nearest = helper }
        }
        guard room < 2, bracketed || air >= 10 || nearest.id == support?.defender.id else { return nil }
        let position = RouteCatchRun.MarkerPosition.atRoute(receiver: receiver, defender: nearest, distance: room,
                                                            vertical: vertical, air: air, shell: shell, lead: lead, seed: seed)
        return Arrival(defender: nearest, distance: room,
                       markerTrackedBall: !bracketed && nearest.id == defender.id && sawFlight && room < initial,
                       position: position)
    }

    /// Placement is relative to the route. The nearer shoulder depends on the marker's leverage.
    static func recoversToBall(_ arrival: Arrival, receiver: Athlete, placement: Double, seed: UInt64) -> Bool {
        let offset = 1.10 * sqrt(placement)
        var draw = RandomSource(seed: seed ^ 0xd21e03a9fc746291)
        let bearing = 2 * Double.pi * draw.unit()
        return reachesBallFirst(arrival, receiver: receiver, short: offset * cos(bearing), across: offset * sin(bearing), receiverBack: 0)
    }

    static func reachesBallFirst(_ arrival: Arrival, receiver: Athlete, short: Double, across: Double, receiverBack: Double) -> Bool {
        guard arrival.markerTrackedBall else { return false }
        let remaining = hypot(arrival.position.forward + short, arrival.position.lateral - across)
        let receiverDistance = hypot(short - receiverBack, across)
        guard remaining < receiverDistance else { return false }
        let reach = max(0.45, min(0.90, 0.68 + (arrival.defender.skills.technique - receiver.skills.hands) * 0.003))
        return remaining <= reach
    }

    /// On a short vertical throw, the receiver can slow his stride while the ball is still in flight.
    /// Sample the miss outside the original catch radius and keep both players on that same trajectory.
    static func adjustToShortThrow(geometry: ThrowGeometry, flight: Double, quarterback: Athlete,
                                   receiver: Athlete, marker: Arrival?, miss: Double, seed: UInt64) -> (short: Int, touched: Bool, atBall: Arrival?)? {
        var draw = RandomSource(seed: seed ^ 0xd21e03a9fc746291)
        let bearing = 2 * Double.pi * draw.unit()
        let scatter = geometry.length * geometry.angularScatter(technique: quarterback.skills.technique)
        let offset = sqrt(1.10 * 1.10 - 2 * scatter * scatter * log(max(0.0001, 1 - miss)))
        let back = offset * cos(bearing), across = offset * sin(bearing)
        guard back > 0 else { return nil }
        let reaction = 0.65 + 0.32 * draw.unit() - 0.004 * (receiver.skills.awareness - 68)
        let responding = max(0, flight - reaction)
        let braking = min(1.5, 0.5 * (4.0 + (receiver.skills.technique - 68) * 0.025) * responding * responding)
        let receiverBack = min(braking, back)
        guard hypot(back - receiverBack, across) <= 1.10 else { return nil }
        let touched = marker.map { reachesBallFirst($0, receiver: receiver, short: back, across: across, receiverBack: receiverBack) } ?? false
        return (max(1, Int(back.rounded())), touched, marker?.relativeToBall(short: back, across: across))
    }

    /// The quarterback and receiver have completed their part of an otherwise catchable throw.
    /// A second defender still needs to reach around the receiver and play the ball legally.
    static func challenge(_ arrival: Arrival, receiver: Athlete, quarterback: Athlete,
                          placement: Double, seed: UInt64) -> PassResult? {
        let defender = arrival.defender
        var draw = RandomSource(seed: seed ^ 0xa2d17fc96034be85)
        let reach = 0.57 + (1 - arrival.distance) * 0.21 + (placement - 0.5) * 0.60
            + (defender.skills.awareness - receiver.skills.technique) * 0.004
            + (defender.skills.technique - receiver.skills.hands) * 0.005 - (quarterback.skills.technique - 68) * 0.0025
        guard draw.unit() < min(0.91, max(0.03, reach)) else { return nil }
        let secure = 0.18 + (defender.skills.hands - receiver.skills.hands) * 0.004 + (placement - 0.5) * 0.18
        return draw.unit() < min(0.44, max(0.035, secure)) ? .intercepted : .incomplete
    }
}
