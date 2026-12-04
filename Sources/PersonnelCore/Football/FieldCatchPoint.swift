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
    static let markerChartDepth = 10

    struct Arrival {
        let defender: Athlete
        let distance: Double
        let markerTrackedBall: Bool
        /// Where he is beside the route. The contest for the ball and the first tackle both start here.
        let position: RouteCatchRun.MarkerPosition

        /// The same marker measured from a ball caught short of the route and across it.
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
        // A target in the end zone is still covered. The same leverage and flight decide who reaches it.
        guard bracketed || (air >= 6 && (receiver.position == .wr || receiver.position == .te)) else { return nil }
        let depth = Double(air)
        let leverage = markerLeverage(receiver: receiver, defender: defender, shell: shell, air: air,
                                      vertical: vertical, lead: lead, seed: seed)
        let initial = leverage.initial, sawFlight = leverage.sawFlight, flight = leverage.flight
        var room = leverage.room
        var nearest = defender
        var position = markerPosition(receiver: receiver, defender: defender, distance: room, shell: shell, air: air,
                                      vertical: vertical, lead: lead, seed: seed)
        if let support {
            var path = RandomSource(seed: seed ^ 0x63e5616b9ef67abb)
            let inside = alignment == .slot || alignment == .attached
            let helper = support.defender
            let helpRoom: Double
            if bracketed, let bracket, bracket.safety.id == helper.id {
                helpRoom = bracket.distanceToRoute(airYards: air, release: releaseTime, flight: travel, seed: seed)
            } else if vertical || air >= 20 {
                helpRoom = deepHelp(support, inside: inside, flight: flight, path: &path).room
            } else {
                // An available safety must see the break and actually drive from his landmark.
                let landmark = highSupport(support, alignment: alignment, shell: shell, release: releaseTime, seed: seed, goal: goal)
                helpRoom = landmark.distanceAtArrival(width: 0, depth: depth, flight: travel)
            }
            if helpRoom < room {
                room = helpRoom
                nearest = helper
                position = markerPosition(receiver: receiver, defender: helper, distance: room, shell: shell, air: air,
                                          vertical: vertical, lead: lead, seed: seed)
            }
        }
        guard room < 2, bracketed || air >= markerChartDepth || nearest.id == support?.defender.id else { return nil }
        return Arrival(defender: nearest, distance: room,
                       markerTrackedBall: !bracketed && nearest.id == defender.id && sawFlight && room < initial,
                       position: position)
    }

    /// The receiver's own marker as the ball arrives, wherever he is. An interception by the marker starts here.
    static func marker(receiver: Athlete, defender: Athlete, shell: Coverage, air: Int, vertical: Bool,
                       lead: Double, travel: Double? = nil, seed: UInt64) -> (arrival: Arrival, sawFlight: Bool) {
        let leverage = markerLeverage(receiver: receiver, defender: defender, shell: shell, air: max(0, air),
                                      vertical: vertical, lead: lead, travel: travel, seed: seed)
        let position = markerPosition(receiver: receiver, defender: defender, distance: leverage.room, shell: shell,
                                      air: air, vertical: vertical, lead: lead, seed: seed)
        return (Arrival(defender: defender, distance: leverage.room, markerTrackedBall: false, position: position),
                leverage.sawFlight)
    }

    private static func markerPosition(receiver: Athlete, defender: Athlete, distance: Double, shell: Coverage, air: Int,
                                       vertical: Bool, lead: Double, seed: UInt64) -> RouteCatchRun.MarkerPosition {
        .atRoute(receiver: receiver, defender: defender, distance: distance, vertical: vertical, air: air,
                 shell: shell, lead: lead, seed: seed)
    }

    /// The first defender's distance from the receiver at release and as the ball arrives. The relative
    /// speed and the defender's view of the ball determine whether that window widens during the throw.
    static func markerLeverage(receiver: Athlete, defender: Athlete, shell: Coverage, air: Int, vertical: Bool,
                               lead: Double, travel: Double? = nil, seed: UInt64) -> (initial: Double, flight: Double, room: Double, sawFlight: Bool) {
        let depth = Double(air)
        let initialScale = air < 20 ? 1.80 : max(1.20, 1.55 - (depth - 20) * 0.020)
        let initial = min(12, max(0.45, initialScale * exp(1.95 * lead)))
        let flight = min(2.6, travel ?? (0.30 + depth / 26))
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
        return (initial, flight, min(15, max(0.15, initial + flight * change)), sawFlight)
    }

    /// The ball's miss from the receiver's route: yards short of him and yards across toward the marker's side.
    static func ballOffset(placement: Double, seed: UInt64) -> (short: Double, across: Double) {
        let offset = 1.10 * sqrt(placement)
        var draw = RandomSource(seed: seed ^ 0xd21e03a9fc746291)
        let bearing = 2 * Double.pi * draw.unit()
        return (offset * cos(bearing), offset * sin(bearing))
    }

    /// A marker who watched the ball must get a hand to it before the receiver. A trailing marker can reach
    /// an underthrown ball, a marker in front an overthrown one, and only on his side of the route.
    static func recoversToBall(_ arrival: Arrival, receiver: Athlete, placement: Double, seed: UInt64) -> Bool {
        guard arrival.markerTrackedBall else { return false }
        let ball = ballOffset(placement: placement, seed: seed)
        return reachesBallFirst(arrival.position, defender: arrival.defender, receiver: receiver, short: ball.short, across: ball.across)
    }

    static func reachesBallFirst(_ position: RouteCatchRun.MarkerPosition, defender: Athlete, receiver: Athlete,
                                 short: Double, across: Double, receiverBack: Double = 0) -> Bool {
        let remaining = hypot(position.forward + short, position.lateral - across)
        return canReachBall(remaining, before: hypot(short - receiverBack, across), defender: defender, receiver: receiver)
    }

    private static func canReachBall(_ distance: Double, before receiverDistance: Double,
                                     defender: Athlete, receiver: Athlete) -> Bool {
        let reach = max(0.45, min(0.90, 0.68 + (defender.skills.technique - receiver.skills.hands) * 0.003))
        return distance < receiverDistance && distance <= reach
    }

    /// Sample an errant ball outside the receiver's catch radius at the throw's actual distance.
    private static func missedBall(geometry: ThrowGeometry, technique: Double, quantile: Double,
                                   draw: inout RandomSource) -> (short: Double, across: Double) {
        let bearing = 2 * Double.pi * draw.unit()
        let scatter = geometry.length * geometry.angularScatter(technique: technique)
        let offset = sqrt(1.10 * 1.10 - 2 * scatter * scatter * log(max(0.0001, 1 - quantile)))
        return (offset * cos(bearing), offset * sin(bearing))
    }

    static func contestShortThrow(_ marker: Arrival?, receiver: Athlete, geometry: ThrowGeometry, travel: Double,
                                  help: ReceptionHelpAssignments?, quarterback: Athlete, passDraw: Double,
                                  placementWindow: Double, seed: UInt64) -> Arrival? {
        let ball: (short: Double, across: Double)
        if passDraw < placementWindow {
            ball = ballOffset(placement: passDraw / placementWindow, seed: seed)
        } else {
            var draw = RandomSource(seed: seed ^ 0xd21e03a9fc746291)
            let quantile = (passDraw - placementWindow) / (1 - placementWindow)
            ball = missedBall(geometry: geometry, technique: quarterback.skills.technique, quantile: quantile, draw: &draw)
        }
        var nearest: Arrival?
        if let marker, reachesBallFirst(marker.position, defender: marker.defender, receiver: receiver,
                                       short: ball.short, across: ball.across) {
            nearest = marker.relativeToBall(short: ball.short, across: ball.across)
        }
        guard let help else { return nearest }
        // A free hook defender can rally from his own landmark while the pass is in flight.
        let sign = help.sign(of: receiver, seed: seed)
        let width = (geometry.lateralDistance + ball.across) * sign
        let depth = Double(geometry.airYards) - ball.short
        let receiverDistance = hypot(ball.short, ball.across)
        for pursuer in help.pursuers where travel > ReceptionPursuer.reaction(pursuer.defender) {
            let distance = pursuer.distanceAtArrival(width: width, depth: depth, flight: travel)
            guard distance < (nearest?.distance ?? .infinity),
                  canReachBall(distance, before: receiverDistance, defender: pursuer.defender, receiver: receiver) else { continue }
            let forward = pursuer.depth - depth
            let lateral = (pursuer.width - width) * sign
            let scale = distance / max(0.01, hypot(forward, lateral))
            nearest = Arrival(defender: pursuer.defender, distance: distance, markerTrackedBall: false,
                position: .init(forward: forward * scale, lateral: lateral * scale, motion: 0))
        }
        return nearest
    }

    /// On an underthrown deep ball the receiver can slow his stride while it is still in the air. The miss is
    /// sampled outside his catch radius on the bearing the contest uses, and his marker plays the same ball.
    static func adjustToShortThrow(geometry: ThrowGeometry, flight: Double, quarterback: Athlete, receiver: Athlete,
                                   marker: Arrival?, miss: Double, seed: UInt64) -> (short: Int, touched: Bool, atBall: Arrival?)? {
        var draw = RandomSource(seed: seed ^ 0xd21e03a9fc746291)
        let (back, across) = missedBall(geometry: geometry, technique: quarterback.skills.technique, quantile: miss, draw: &draw)
        guard back > 0 else { return nil }
        // He has to see the ball is short, then brake. Awareness shortens the read and technique the stop.
        let reaction = 0.65 + 0.32 * draw.unit() - 0.004 * (receiver.skills.awareness - 68)
        let responding = max(0, flight - reaction)
        let braking = min(1.5, 0.5 * (4.0 + (receiver.skills.technique - 68) * 0.025) * responding * responding)
        let receiverBack = min(braking, back)
        guard hypot(back - receiverBack, across) <= 1.10 else { return nil }
        let touched = marker.map {
            $0.markerTrackedBall && reachesBallFirst($0.position, defender: $0.defender, receiver: receiver,
                                                     short: back, across: across, receiverBack: receiverBack)
        } ?? false
        return (max(1, Int(back.rounded())), touched, marker?.relativeToBall(short: back, across: across))
    }

    /// A safety helping on a deep throw: how far he still is from the receiver as the ball arrives,
    /// and how fast he is closing on that spot.
    private static func deepHelp(_ support: RouteSupport, inside: Bool, flight: Double,
                                 path: inout RandomSource) -> (room: Double, closing: Double) {
        let angle = (support.acrossField ? 4.6 : inside ? 2.3 : 3.0) + 5.2 * path.unit()
        let helper = support.defender
        let drive = 1.15 + (helper.skills.awareness - 70) * 0.015 + (helper.skills.speed - 70) * 0.018
        return (max(0.4, angle - flight * drive), max(0, drive))
    }

    /// The same deep safety on the field as the ball arrives. He is as far from the receiver as the catch
    /// point decided. His own drop says where: ahead of the receiver when it has carried him deeper than
    /// the catch, trailing when the route has run past him, and inside the receiver by his width. Width is
    /// measured from the receiver's catch landmark. He starts reacting to the catch from that spot.
    static func deepSupport(_ support: RouteSupport, alignment: ReceiverAlignment?, shell: Coverage, air: Int,
                            release: Double, travel: Double, seed: UInt64, goal: Int? = nil) -> ReceptionPursuer {
        var path = RandomSource(seed: seed ^ 0x63e5616b9ef67abb)
        let inside = alignment == .slot || alignment == .attached
        let flight = min(2.6, 0.30 + Double(air) / 26)
        let help = deepHelp(support, inside: inside, flight: flight, path: &path)
        // His landmark and drop come from their own draw, so the catch point above is unchanged.
        var spot = RandomSource(seed: seed ^ 0x5d3a91c7e2b4f608)
        let startingDepth = (shell == .press ? 10.5 : 7.5) + spot.unit() * 8.5
        let dropSpeed = 0.35 + 4 * spot.unit()
        let drop = max(0, release + travel - 0.35) * dropSpeed
        let depth = goal.map { helpLandmark(start: startingDepth, drop: drop, goal: $0).depth } ?? startingDepth + drop
        let width = support.acrossField ? 11.5 + spot.unit() * 12
            : (inside ? 0.6 + spot.unit() * 14 : 1.3 + spot.unit() * 21)
        let ahead = depth - Double(air), across = -width
        let bearing = max(0.01, hypot(across, ahead))
        let (unitAcross, unitAhead) = (across / bearing, ahead / bearing)
        return ReceptionPursuer(defender: support.defender, width: help.room * unitAcross, depth: Double(air) + help.room * unitAhead,
                                lateralSpeed: -unitAcross * help.closing, depthSpeed: -unitAhead * help.closing,
                                fromHigh: true, since: travel)
    }

    /// A helping safety's depth when the ball is thrown. He cannot settle deeper than the end line,
    /// and once he reaches it he stops retreating.
    static func helpLandmark(start: Double, drop: Double, goal: Int) -> (depth: Double, settled: Bool) {
        let endLine = Double(goal + 10)
        return start + drop > endLine ? (endLine, true) : (start + drop, false)
    }

    /// The safety's landmark, momentum and reaction at release. They are the same before
    /// and after the catch. Width is measured from the receiver's catch landmark.
    /// With the goal line known, his landmark stays inside the end line.
    static func highSupport(_ support: RouteSupport, alignment: ReceiverAlignment?, shell: Coverage,
                            release: Double, seed: UInt64, goal: Int? = nil) -> ReceptionPursuer {
        var path = RandomSource(seed: seed ^ 0x63e5616b9ef67abb)
        let inside = alignment == .slot || alignment == .attached
        let startingDepth = (shell == .press ? 10.5 : 7.5) + path.unit() * 8.5
        var dropSpeed = 0.35 + 4 * path.unit()
        let drop = max(0, release - 0.35) * dropSpeed
        var landmark = startingDepth + drop
        if let goal {
            let held = helpLandmark(start: startingDepth, drop: drop, goal: goal)
            landmark = held.depth
            if held.settled { dropSpeed = 0 }
        }
        let width = support.acrossField ? 11.5 + path.unit() * 12
            : (inside ? 0.6 + path.unit() * 14 : 1.3 + path.unit() * 21)
        // A safety carrying another route may still be drifting across or away from
        // this spot. He must turn and build speed before he can close the window.
        let lateralSpeed = (path.unit() - 0.5) * 8
        return ReceptionPursuer(defender: support.defender, width: -width, depth: landmark,
                                lateralSpeed: lateralSpeed, depthSpeed: dropSpeed, fromHigh: true)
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
