import Foundation

enum RouteCatchRun {
    /// Where the marker is beside the receiver's route as the ball arrives. The same position decides
    /// whether he can reach the ball, how he meets the receiver after a catch and where an interception starts.
    struct MarkerPosition: Equatable {
        /// The marker's distance upfield of the receiver. Negative when he trails.
        let forward: Double
        /// His distance across from the route, measured toward his own side.
        let lateral: Double
        /// How far the receiver has turned from his stem toward the ball.
        let motion: Double

        static func atRoute(receiver: Athlete, defender: Athlete, distance: Double, vertical: Bool,
                            air: Int, shell: Coverage, lead: Double, seed: UInt64) -> Self {
            var path = RandomSource(seed: seed ^ 0xdc6733219a103875)
            // A defender is likelier to be trailing a long stem, particularly in man coverage.
            let stem = min(1, max(0, Double(air - 9) / 15))
            let shortTrail = shell == .press ? 0.10 : 0.07
            let fullTrail = vertical ? 0.69 : (shell == .press ? 0.36 : 0.23)
            let headStart = (receiver.skills.speed - defender.skills.speed) * 0.002 + max(-0.06, min(0.06, lead * 0.09))
            let trailing = path.unit() < shortTrail + (fullTrail - shortTrail) * stem + headStart
            let bearing = 0.15 + 0.85 * path.unit()
            let forward = distance * (trailing ? -bearing : bearing)
            return Self(forward: forward, lateral: sqrt(max(0, distance * distance - forward * forward)), motion: path.unit())
        }
    }

    struct Contact {
        let minimum, room: Double
        let square: Double
        let passedMarker: Bool
        let leverage: CatchLeverage
        /// The marker's distance upfield of the receiver as the ball arrives. Negative when he trails.
        let forward: Double
        /// The receiver's speed upfield at the catch point. A receiver who has settled has none.
        let upfieldPace: Double
        /// The marker's distance from the receiver as the ball arrives.
        let distance: Double

        /// How this marker meets the receiver when he is the one who holds him: square as he is placed,
        /// at the speed he builds over the gap he has to close.
        func held(by marker: Athlete) -> ReceptionHelpAssignments.HeldContact {
            .init(pace: upfieldPace, square: square, closing: ReceptionPursuer.speed(marker, after: distance))
        }

        init(receiver: Athlete, marker: FieldCatchPoint.Arrival, placement: Double, vertical: Bool,
             pattern: VerticalPattern?, breaksAtMarker: Bool, air: Int, lead: Double) {
            let defender = marker.defender
            let distance = marker.distance
            let forward = marker.position.forward
            self.forward = forward
            self.distance = distance
            if forward < -0.30 { leverage = .trailing }
            else if forward > 0.30 { leverage = .inFront }
            else { leverage = .alongside }
            let motion = marker.position.motion
            let depth = min(1.0, max(0, Double(air - 12) / 16.0))
            let likelyInStride: Double
            switch pattern {
            case .go: likelyInStride = 0.70 + 0.23 * depth
            case .post: likelyInStride = 0.50 + 0.30 * depth
            case .corner: likelyInStride = 0.47
            case nil:
                if vertical {
                    likelyInStride = 0.60 + 0.25 * depth
                } else {
                    likelyInStride = breaksAtMarker ? 0.035 : 0.18 + min(0.16, max(0, lead * 0.20))
                }
            }
            let placementTurn = motion + (placement - 0.50) * 0.35
            let inStride = placementTurn < likelyInStride
            let movingForward = placementTurn < likelyInStride + (vertical ? 0.15 : breaksAtMarker ? 0.16 : 0.30)
            // A receiver caught in stride is running at his own full speed, the same speed every chase after the catch uses.
            let top = OpenFieldChase.topSpeed(receiver)
            let pace: Double
            if inStride { pace = top }
            else if movingForward { pace = 2.65 + (receiver.skills.speed - 68) * 0.018 }
            else { pace = 0.7 + 0.8 * (1 - motion) }
            upfieldPace = movingForward ? pace : 0
            let trail = min(1, max(0, 0.5 - forward * 0.67))
            let closing = max(0.70, 1.00 + (defender.skills.speed - receiver.skills.speed) * 0.012)
            let near = min(1, max(0, (1.65 - distance) / 1.40))
            let width = abs(marker.position.lateral)
            let excess = max(0, distance - 1.4)
            // A marker beside the runner can wrap him. A trailing marker outside arm's
            // reach first has to close the gap while the receiver is still moving.
            let wrap = inStride ? 0.66 : 0.18
            let time = 0.32 + 0.46 * trail + max(0, -forward - wrap) / closing
                + max(0, width - 0.70) / 4.5 + max(0, forward - 1) / 6.5
            let balance = inStride ? -0.38 : movingForward ? -0.08 : 0.18
            let angle = min(1, max(0, (forward + 1.0) / 1.8 + (near - 0.35) * 0.46 + balance))
            square = angle / (1 + 0.24 * excess)
            let acceleration = max(0, 5.7 - pace) * min(1.0, time) * time * 0.5
            let strideBeforeContact = inStride ? max(0.65, 1.80 - square) : movingForward ? max(0, 0.80 - 0.5 * square) : 0
            room = min(36, 1.10 + pace * time + acceleration)
            minimum = strideBeforeContact * (1 - 0.78 * near)
            passedMarker = inStride && forward < -0.75
        }
    }

    struct Result {
        let yards: Int
        let pursuit: CatchPursuit?
        let tackler: Int?
        /// Yards gained after beating the first defender. Film keeps only his name.
        var missedGap: Int? = nil
        /// The free underneath defender who rallied to the catch and met the receiver first, in place of his marker.
        var rallied: Athlete? = nil
        /// How the defender who met the receiver in place of his marker hit him.
        var met: ReceptionHelpAssignments.HeldContact? = nil
    }

    /// A free underneath defender who can reach an open short catch, and the yards after the catch
    /// at which he meets the receiver.
    struct Rally {
        let defender: Athlete
        let yards: Int
        /// How he hits the receiver: from his own spot, at the speed he built running there.
        var contact: ReceptionHelpAssignments.HeldContact? = nil
    }

    /// Short catches only: past ten yards the hook defenders have no angle a marker would not have first.
    static let rallyDepth = 10

    /// The earliest free underneath defender to reach the receiver as he runs upfield from the catch point.
    /// Each defender reads the throw from his spot at release and runs to where the receiver will be.
    /// The receiver accelerates to him as he would to any first defender. No draw is made.
    static func rally(receiver: Athlete, pursuers: [ReceptionPursuer], excluded: Set<Int>, width: Double,
                      air: Int, flight: Double) -> Rally? {
        guard air < rallyDepth else { return nil }
        return earliestMeeting(receiver: receiver, pursuers: pursuers, excluded: excluded, width: width, air: air, flight: flight)
    }

    /// The route's supporting safety running from his own spot to where the receiver will be, at any depth.
    /// When he gets there before the marker he is the one who meets the receiver (#394).
    static func supportMeeting(receiver: Athlete, safety: ReceptionPursuer, width: Double, air: Int, flight: Double) -> Rally? {
        earliestMeeting(receiver: receiver, pursuers: [safety], excluded: [], width: width, air: air, flight: flight)
    }

    private static func earliestMeeting(receiver: Athlete, pursuers: [ReceptionPursuer], excluded: Set<Int>, width: Double,
                                        air: Int, flight: Double) -> Rally? {
        let pace = max(3.0, OpenFieldChase.topSpeed(receiver) * 0.5)
        var earliest: Rally?
        for pursuer in pursuers where !excluded.contains(pursuer.defender.id) {
            for yards in 0...12 {
                if let earliest, yards >= earliest.yards { break }
                let spot = Double(air + yards)
                if pursuer.distanceAtArrival(width: width, depth: spot, flight: flight + Double(yards) / pace) <= 1 {
                    let run = hypot(width - pursuer.width, spot - pursuer.depth)
                    let contact = ReceptionHelpAssignments.HeldContact(
                        pace: pace, square: ReceptionHelpAssignments.leverage(pursuer, width: width, depth: spot),
                        closing: ReceptionPursuer.speed(pursuer.defender, after: run, fromHigh: pursuer.fromHigh))
                    earliest = Rally(defender: pursuer.defender, yards: yards, contact: contact)
                    break
                }
            }
        }
        return earliest
    }

    /// A receiver's quality at breaking a tackle after the catch.
    static func breakingTackles(_ receiver: Athlete) -> Double {
        receiver.skills.speed * 0.35 + receiver.skills.power * 0.35 + receiver.skills.technique * 0.30
    }

    /// A defender's quality at making a tackle in the open field.
    static func tackling(_ defender: Athlete) -> Double {
        defender.skills.technique * 0.50 + defender.skills.awareness * 0.25 + defender.skills.power * 0.25
    }

    /// The change in a tackle's odds for each point of tackling quality against the runner's.
    static let tackleQualityWeight = 0.0035

    /// Between a tackler and a runner of equal quality, a wrap is as likely to take the runner's legs as to
    /// leave him fighting on his feet. This even split is an assumption, not fit to any league number.
    static let cleanWrapEven = 0.5

    /// The chance a first tackler who holds the receiver wraps him cleanly enough to take him over (#394),
    /// moved by the same tackler-against-runner terms and weight that decide whether he makes the tackle.
    static func cleanWrap(receiver: Athlete, tackler: Athlete) -> Double {
        cleanWrapEven + (tackling(tackler) - breakingTackles(receiver)) * tackleQualityWeight
    }

    static func resolve(receiver: Athlete, defender: Athlete, support: RouteSupport?, air: Int, vertical: Bool,
                        open: Bool, releaseLead: Double, yardsToGoal: Int, shell: Coverage, approach: Contact? = nil,
                        rally: Rally? = nil, supportMeets: Rally? = nil, seed: UInt64) -> Result {
        let remaining = yardsToGoal - air
        var run = RandomSource(seed: seed ^ 0xaf29cac698d810c1)
        var angle = RandomSource(seed: seed ^ 0x7d30f5a10ede151f)
        let runningPast = approach?.passedMarker ?? (vertical && air >= 20)
        let lead = open || (approach?.passedMarker == true) ? min(1, max(0, releaseLead)) : 0
        let freeRoom = open ? (runningPast ? 5.0 : 6.3) + 2.3 * lead : 2.0
        let cushion = approach?.room ?? freeRoom
        let closingSpeed = receiver.skills.speed - defender.skills.speed
        let minimum = approach?.minimum ?? 0
        var firstContact = max(0, Int(minimum + run.unit() * max(1, cushion + closingSpeed * 0.05 - minimum)))
        let runner = breakingTackles(receiver)
        let marker = defender

        // A defender in phase can meet the receiver as he secures an intermediate pass.
        let inPhase = approach?.square ?? (open ? max(0, 1 - lead * 1.55) : 1)
        let readsBall = (marker.skills.awareness + marker.skills.technique - 136) * 0.002
        if let approach {
            if angle.unit() < max(0.02, 0.06 + (0.46 + readsBall) * approach.square) { firstContact = 0 }
        } else if (9..<20).contains(air) && angle.unit() < max(0, (0.40 + readsBall) * inPhase) {
            firstContact = 0
        }
        // On an open short catch a free underneath defender rallying to the ball can get there before the marker.
        var first = marker
        var rallied: Athlete?
        var met: ReceptionHelpAssignments.HeldContact?
        if open, !runningPast, air < rallyDepth, let rally, rally.yards < firstContact {
            first = rally.defender
            rallied = rally.defender
            met = rally.contact
            firstContact = rally.yards
        }
        // The supporting safety who reaches the receiver's path before anyone else meets him himself.
        // Then no high safety is left behind the play, and the marker only chases.
        var contact = approach
        if let supportMeets, supportMeets.yards < firstContact {
            first = supportMeets.defender
            rallied = supportMeets.defender
            met = supportMeets.contact
            firstContact = supportMeets.yards
            contact = nil
        }
        let tackler = tackling(first)
        let safety = rallied?.id == support?.defender.id ? nil : support?.defender
        let across = safety != nil && support?.acrossField == true
        var goalLineStop: Int?
        if let safety, yardsToGoal <= 16, remaining <= 7 {
            // The high safety can set his feet in front of the scoring line. Someone
            // crossing from the far side has less time to square up.
            let reads = (shell == .quarters ? 0.86 : 0.64) + (safety.skills.awareness - 69) * 0.008 - (across ? 0.30 : 0)
            if angle.unit() < reads {
                let meetingPoint = max(0, remaining - 1 - Int(angle.unit() * 2))
                let finish = safety.skills.awareness * 0.40 + safety.skills.technique * 0.40 + safety.skills.power * 0.20
                if angle.unit() > chance(0.20 + (runner - finish) * 0.006 + lead * 0.09) { goalLineStop = meetingPoint }
            }
        }
        func finish(at distance: Int, beatFirst: Bool, stoppedBySupport: Bool = false) -> Result {
            let stop = min(distance, goalLineStop ?? Int.max)
            let beaten = beatFirst && firstContact < min(stop, remaining) ? first.id : nil
            let helpStopped = stop < remaining && (stop < distance || stoppedBySupport)
            let helper = helpStopped ? safety?.id : nil
            let evidence = beaten == nil && helper == nil ? nil : CatchPursuit(beatenDefenderID: beaten, supportTacklerID: helper)
            // No named defender remains when the receiver beats both pursuit angles.
            let firstHeld = !beatFirst && stop == firstContact && stop < remaining
            let tackler = helper ?? (firstHeld ? first.id : nil)
            return Result(yards: min(stop, remaining), pursuit: evidence, tackler: tackler,
                          missedGap: beaten == nil ? nil : min(stop, remaining) - firstContact, rallied: rallied, met: met)
        }
        let baseMiss = contact.map { 0.145 - 0.087 * $0.square } ?? (open ? 0.115 : 0.058)
        let miss = baseMiss + (runningPast ? 0.091 : 0) + lead * 0.092 + (runner - tackler) * tackleQualityWeight
        guard run.unit() < max(0.015, min(0.55, miss)) else { return finish(at: firstContact, beatFirst: false) }

        let readsAngle = safety.map { ($0.skills.awareness + $0.skills.speed - 140) * 0.055 } ?? 0
        let stride = (runningPast ? 4.0 : 0) + lead * 3
        let trailing = across || (vertical && open && (air >= 25 || shell != .quarters && air >= 18))
        var nextAngle = (safety == nil ? 5.0 : trailing ? 6.0 : 2.0) + run.unit() * (9 + stride) - readsAngle
        var headStart = 0.0
        if !runningPast, open, safety != nil {
            let safetyDepth = min(Double(yardsToGoal), shell == .quarters ? 14 : 12)
            let space = max(0, safetyDepth - Double(air + firstContact))
            let clearStep = min(1, max(0, (lead - 0.12) * 2.2))
            nextAngle += clearStep * (space * 0.50 + (across ? 3.0 : 0.7))
            headStart = clearStep * (across ? 0.22 : shell == .quarters ? 0.12 : 0.16)
        }
        let recovered = firstContact + max(1, Int(nextAngle))
        let pursuitSpeed = safety?.skills.speed ?? first.skills.speed
        let escape = (safety == nil ? 0.21 : trailing ? 0.22 : 0.12) + (runningPast ? 0.11 : 0)
            + (receiver.skills.speed - pursuitSpeed) * 0.004 + headStart
        guard run.unit() < max(0.02, min(0.60, escape)) else {
            return finish(at: recovered, beatFirst: true, stoppedBySupport: safety != nil)
        }
        let distance = run.unit()
        return finish(at: recovered + 5 + Int(distance * distance * (26 + receiver.skills.speed * 0.39)), beatFirst: true)
    }
}
