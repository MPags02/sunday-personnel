import Foundation

/// A defender's spot and velocity when the ball is released. Width is measured across
/// the field from the ball and depth downfield from the line. He needs time to react,
/// turn and accelerate before he can close on a spot.
struct ReceptionPursuer {
    let defender: Athlete
    let width, depth: Double
    var lateralSpeed = 0.0, depthSpeed = 0.0
    var fromHigh = false
    /// Seconds after release at which he is at this spot. Zero for a spot at the throw.
    var since = 0.0
    /// Seconds after release after which he can no longer get anywhere, because a blocker has reached him.
    var until = Double.infinity

    /// Moves a landmark measured from the receiver's catch point onto the field.
    func atReceiver(width catchWidth: Double, sign: Double) -> Self {
        Self(defender: defender, width: (catchWidth + width) * sign, depth: depth,
             lateralSpeed: lateralSpeed * sign, depthSpeed: depthSpeed, fromHigh: fromHigh, since: since)
    }

    /// Time to read the ball and start toward it.
    static func reaction(_ player: Athlete, fromHigh: Bool = false) -> Double {
        fromHigh ? max(0.14, 0.29 - (player.skills.awareness - 68) * 0.004)
                 : max(0.13, 0.29 - (player.skills.awareness - 65) * 0.004)
    }

    static func acceleration(_ player: Athlete, fromHigh: Bool = false) -> Double {
        fromHigh ? 5.2 + (player.skills.speed - 68) * 0.030 : 5.0 + (player.skills.speed - 65) * 0.037
    }

    static func topSpeed(_ player: Athlete, fromHigh: Bool = false) -> Double {
        fromHigh ? 7.7 + (player.skills.speed - 68) * 0.045 : 8.4 + (player.skills.speed - 65) * 0.035
    }

    /// His speed as he arrives after running `distance` yards from a standing start: he builds speed
    /// at his own rate until he reaches his top speed.
    static func speed(_ player: Athlete, after distance: Double, fromHigh: Bool = false) -> Double {
        min(topSpeed(player, fromHigh: fromHigh), sqrt(2 * acceleration(player, fromHigh: fromHigh) * max(0, distance)))
    }

    /// Where he is, and how he is moving, after driving for `flight` seconds on a fixed spot: the catch point.
    /// He holds his course while he reads the throw, then accelerates straight at the spot and settles there.
    func drivenToward(width targetWidth: Double, depth targetDepth: Double, flight: Double) -> Self {
        let reaction = Self.reaction(defender, fromHigh: fromHigh)
        let acceleration = Self.acceleration(defender, fromHigh: fromHigh), topSpeed = Self.topSpeed(defender, fromHigh: fromHigh)
        var x = width, y = depth, vx = lateralSpeed, vy = depthSpeed
        var time = 0.0
        let step = 0.02
        while time < flight - since {
            if time >= reaction {
                let dx = targetWidth - x, dy = targetDepth - y
                let gap = hypot(dx, dy)
                if gap < 0.5 { vx = 0; vy = 0; break }
                // Steer at the spot: turn the velocity toward it while building speed.
                let wantX = dx / gap * topSpeed, wantY = dy / gap * topSpeed
                let ax = wantX - vx, ay = wantY - vy
                let need = hypot(ax, ay)
                let push = min(need, acceleration * step)
                if need > 0 { vx += ax / need * push; vy += ay / need * push }
            }
            x += vx * step; y += vy * step
            time += step
        }
        return Self(defender: defender, width: x, depth: y, lateralSpeed: vx, depthSpeed: vy, fromHigh: fromHigh,
                    since: flight, until: until)
    }

    /// How far from the target spot he still is after running toward it for `flight` seconds.
    func distanceAtArrival(width targetWidth: Double, depth targetDepth: Double, flight: Double) -> Double {
        let flight = max(0, flight - since)
        let across = targetWidth - width, ahead = targetDepth - depth
        let gap = hypot(across, ahead)
        let toward = (depthSpeed * ahead + lateralSpeed * across) / max(0.1, gap)
        let reaction = Self.reaction(defender, fromHigh: fromHigh)
        let driving = max(0, flight - reaction)
        let acceleration = fromHigh ? 5.2 + (defender.skills.speed - 68) * 0.030 : 5.0 + (defender.skills.speed - 65) * 0.037
        let topSpeed = fromHigh ? 7.7 + (defender.skills.speed - 68) * 0.045 : 8.4 + (defender.skills.speed - 65) * 0.035
        let accelerating = min(driving, max(0, topSpeed - toward) / acceleration)
        let closed = toward * (flight - driving + accelerating) + 0.5 * acceleration * accelerating * accelerating
            + topSpeed * (driving - accelerating)
        return max(fromHigh ? 0.35 : 0.2, gap - closed)
    }
}

/// Underneath defenders who are free to rally to a completed pass, and the receivers
/// who aligned on the offense's left.
struct ReceptionHelpAssignments {
    let pursuers: [ReceptionPursuer]
    let leftReceivers: Set<Int>
    let backID: Int
    /// Tests only: sees the contact each held reception starts from.
    var observeHeld: ((HeldContact?) -> Void)? = nil
    /// Underneath defenders carrying another receiver (#439). They watch their own man, not the quarterback, so
    /// they turn to the ball only once it is caught, from where that man took them. They can join a held
    /// receiver's tackle but are no part of the open-field rally or chase.
    var carrying: [ReceptionPursuer] = []

    /// The side of the field the receiver caught the ball on, from the same draw as the help below.
    func sign(of receiver: Athlete, seed: UInt64) -> Double {
        var path = RandomSource(seed: seed ^ 0x7b61d082c61b528f)
        return (receiver.id == backID ? path.unit() < 0.5 : leftReceivers.contains(receiver.id)) ? -1 : 1
    }

    /// A free zone defender can play an inaccurate throw he sees and reaches during the flight.
    /// Defenders carrying another receiver stay on that assignment until the catch.
    func defenderAtOffTargetBall(receiver: Athlete, geometry: ThrowGeometry, flight: Double,
                                 miss: (back: Double, across: Double), yardsToGoal: Int, seed: UInt64) -> Int? {
        guard !pursuers.isEmpty else { return nil }
        let ball = FieldPoint(depth: Double(geometry.airYards) - miss.back,
                              width: (geometry.lateralDistance + miss.across) * sign(of: receiver, seed: seed))
        let distanceAhead = geometry.depthBehindLine + ball.depth
        guard distanceAhead > 0, ball.depth <= Double(yardsToGoal + 10), abs(ball.width) <= 80.0 / 3.0 else { return nil }
        let arrival = flight * hypot(distanceAhead, ball.width) / geometry.length
        var nearest: (id: Int, distance: Double)?
        for pursuer in pursuers {
            let reaction = ReceptionPursuer.reaction(pursuer.defender, fromHigh: pursuer.fromHigh)
            guard arrival >= pursuer.since + reaction, arrival <= pursuer.until else { continue }
            let gap = pursuer.distanceAtArrival(width: ball.width, depth: ball.depth, flight: arrival)
            guard gap <= FieldCatchPoint.handReach(of: pursuer.defender, against: receiver) else { continue }
            let id = pursuer.defender.id
            if let nearest, (nearest.distance, nearest.id) <= (gap, id) { continue }
            nearest = (id, gap)
        }
        return nearest?.id
    }

    /// The receiving run has already fixed the catch, the first tackler and the spot.
    /// The first tackler holds the receiver and drives with him to that same spot. A second
    /// defender is credited only if he can physically reach the receiver before he is down.
    /// One who hits him with the first tackler, or soon enough to take an equal share of the
    /// stop, shares the tackle; a later one helps. The spot, the yards and the first tackler never change.
    func helper(receiver: Athlete, primary: Athlete, geometry: ThrowGeometry, flight: Double, yardsAfterCatch: Int,
                safety: RouteSupport?, alignment: ReceiverAlignment?, shell: Coverage, release: Double, seed: UInt64,
                yardsToGoal: Int? = nil, deep: Bool = false, catchPace: Double? = nil,
                marker: ReceptionPursuer? = nil, contact: HeldContact? = nil) -> (id: Int, shared: Bool)? {
        guard yardsAfterCatch > 0 else { return nil }
        var path = RandomSource(seed: seed ^ 0x7b61d082c61b528f)
        let left = receiver.id == backID ? path.unit() < 0.5 : leftReceivers.contains(receiver.id)
        let sign = left ? -1.0 : 1.0
        let width = geometry.lateralDistance * sign
        var candidates = pursuers
        if let safety {
            candidates.append(Self.supportPursuer(safety, geometry: geometry, sign: sign, alignment: alignment, shell: shell,
                                                  release: release, seed: seed, yardsToGoal: yardsToGoal, deep: deep, flight: flight))
        }
        // A marker who did not meet the receiver first can still join the tackle from where the catch left him.
        if let marker { candidates.append(marker) }
        // Defenders carrying other receivers turn to the ball at the catch.
        for other in carrying where other.defender.id != marker?.defender.id {
            var turned = other
            turned.since = flight
            candidates.append(turned)
        }
        guard !candidates.isEmpty else { return nil }
        // Whether the first tackler's wrap takes the receiver's legs, on its own stream.
        var wrap = RandomSource(seed: seed ^ 0x2c8e5f1a7d4b9036)
        let clean = contact != nil && wrap.unit() < RouteCatchRun.cleanWrap(receiver: receiver, tackler: primary)
        observeHeld?(contact)
        guard let held = Self.held(receiver: receiver, primary: primary, flight: flight, yardsAfterCatch: yardsAfterCatch,
                                   catchPace: catchPace, contact: contact, clean: clean, path: &path) else { return nil }
        return Self.earliest(of: candidates, primary: primary, held: held, width: width, depth: Double(geometry.airYards))
    }

    /// The route's supporting safety after the catch. On a deep throw he is where his own drop and break left
    /// him as the ball arrived. On a shorter one he drives at the catch point through the flight, as in the
    /// contest for the ball, and only after the catch can he read the runner and take an angle to him.
    static func supportPursuer(_ safety: RouteSupport, geometry: ThrowGeometry, sign: Double, alignment: ReceiverAlignment?,
                               shell: Coverage, release: Double, seed: UInt64, yardsToGoal: Int?, deep: Bool,
                               flight: Double) -> ReceptionPursuer {
        if deep {
            return FieldCatchPoint.deepSupport(safety, alignment: alignment, shell: shell, release: release, seed: seed, goal: yardsToGoal)
                .atReceiver(width: geometry.lateralDistance, sign: sign)
        }
        let landmark = safetyLandmark(safety, catchWidth: geometry.lateralDistance, sign: sign, alignment: alignment,
                                      shell: shell, release: release, seed: seed, yardsToGoal: yardsToGoal)
        return landmark.drivenToward(width: geometry.lateralDistance * sign, depth: Double(geometry.airYards), flight: flight)
    }

    /// How the first tackler met the receiver, from the play that put them together (#394).
    struct HeldContact: Equatable {
        /// The receiver's speed upfield as he is met.
        let pace: Double
        /// How squarely the tackler meets him: 1 head on, 0.5 from the side, 0 from behind.
        let square: Double
        /// The tackler's own speed as he hits him.
        let closing: Double
    }

    /// A running player's center of mass, about hip height: near one yard on a six-foot player.
    /// It is a body measure, not a tuned value.
    static let hipHeight = 1.0

    /// The share of a square tackler's speed his hit takes out of the receiver. The two collide and move on
    /// together, so the receiver's change of speed is the tackler's share of their combined mass. Receivers and
    /// the defensive backs and linebackers who tackle them are close enough in weight to call it half.
    /// It is a body measure, not a tuned value.
    static let hitShare = 0.5

    /// How long a wrapped receiver can stay on his feet before the contact takes him over.
    /// The tackler's grip takes the part of his speed he does not keep away from his legs, and a square tackler's
    /// hit takes `hitShare` of his own speed. With his legs stopped under him, his upper body keeps going and turns
    /// over his hips: a quarter turn of radius `hipHeight` at that speed. Gravity only hurries the fall, so this is
    /// the longest he can last. A receiver met slowly and from the side has no such fall coming, and the hold is the
    /// ordinary wrestle drawn in `held`.
    static func fall(_ contact: HeldContact, entrySpeed: Double, grip: Double) -> Double {
        let impact = entrySpeed * (1 - grip) + hitShare * contact.square * contact.closing
        return impact > 0 ? Double.pi / 2 * hipHeight / impact : .infinity
    }

    /// A receiver held by his first tackler: how far he drives before he is down, and when and
    /// where (yards past the catch) the first tackler met him.
    struct Held {
        let drive: HeldRunDrive
        let atContact, before: Double
    }

    /// The receiver's pace after the catch and how long he stays up once he is held.
    static func held(receiver: Athlete, primary: Athlete, flight: Double, yardsAfterCatch: Int, catchPace: Double?,
                     contact: HeldContact? = nil, clean: Bool = false, path: inout RandomSource) -> Held? {
        let stride = min(1, Double(yardsAfterCatch) / 5)
        let speed = max(2.0, 3.1 + 2.2 * stride + (receiver.skills.speed - 68) * 0.028 + path.unit() - 0.5)
        let afterCatch = speed * (0.30 + 0.58 * stride + 0.24 * path.unit())
        // A receiver caught in stride is still running at that pace when he is met.
        let atCatch = contact?.pace ?? catchPace ?? 1.6
        let forwardSpeed = max(afterCatch, atCatch)
        let balance = (receiver.skills.power + receiver.skills.technique - primary.skills.power - primary.skills.technique) / 2
        let wrestle = max(0.35, min(2.15, 0.65 + 0.90 * path.unit() + balance * 0.009))
        let grip = HeldRunDrive.grip(runner: receiver, tackler: primary, tired: 0)
        // A clean wrap takes him over, ending the hold sooner than the wrestle would. One that leaves him on
        // his feet is the ordinary wrestle.
        let duration = contact.map { clean ? min(wrestle, fall($0, entrySpeed: forwardSpeed, grip: grip)) : wrestle } ?? wrestle
        let soloTravel = min(Double(yardsAfterCatch), forwardSpeed * grip * duration / 2)
        guard let drive = HeldRunDrive(soloTravel: soloTravel, entrySpeed: forwardSpeed, runner: receiver,
                                       tackler: primary, tired: 0) else { return nil }
        let before = Double(yardsAfterCatch) - soloTravel
        // He gets to the first tackler at least as fast as any receiver accelerating to a defender.
        let toContact = max(OpenFieldChase.topSpeed(receiver) * 0.5, (forwardSpeed + atCatch) / 2)
        return Held(drive: drive, atContact: flight + before / toContact, before: before)
    }

    /// The first pursuer to reach a held receiver before he is down, and whether he took an equal share.
    /// `width` is the receiver's lane and `depth` the catch, in the pursuers' frame.
    static func earliest(of candidates: [ReceptionPursuer], primary: Athlete, held: Held, width: Double,
                         depth catchDepth: Double) -> (id: Int, shared: Bool)? {
        let drive = held.drive
        let depth = catchDepth + held.before
        var earliest: (helper: Int, time: Double, shared: Bool)?
        for pursuit in candidates where pursuit.defender.id != primary.id {
            // A defender already at the receiver when he was first held joins the wrap at once.
            // Being there is not enough to share it: he has to plant and drive as well.
            let plant = max(0.08, 0.19 - (pursuit.defender.skills.technique - 65) * 0.002)
            var time = 0.1
            while time < drive.untilDown && time < (earliest?.time ?? .infinity) {
                let spot = depth + drive.traveled(at: time)
                let arrival = held.atContact + time - plant
                if arrival <= pursuit.until && pursuit.distanceAtArrival(width: width, depth: spot, flight: arrival) <= 1 {
                    let leverage = Self.leverage(pursuit, width: width, depth: spot)
                    earliest = (pursuit.defender.id, time, drive.equal(at: time, by: pursuit.defender, leverage: leverage))
                    break
                }
                time += 0.05
            }
        }
        return earliest.map { ($0.helper, $0.shared) }
    }

    /// How squarely a pursuer meets the held receiver, from his spot at the throw. One who comes from
    /// downfield takes on the receiver's momentum head on (1), one from the side half of it, and one
    /// chasing from behind (0) only rides the wrap.
    static func leverage(_ pursuit: ReceptionPursuer, width: Double, depth: Double) -> Double {
        let across = width - pursuit.width, ahead = pursuit.depth - depth
        let gap = hypot(across, ahead)
        guard gap > 0.25 else { return 0.5 }
        return max(0, min(1, 0.5 + 0.5 * ahead / gap))
    }

    /// The supporting safety's spot at the throw, on the field. It is the same landmark that decided
    /// the catch point, so with the goal line known it never lies beyond the end line.
    static func safetyLandmark(_ safety: RouteSupport, catchWidth: Double, sign: Double, alignment: ReceiverAlignment?,
                               shell: Coverage, release: Double, seed: UInt64, yardsToGoal: Int?) -> ReceptionPursuer {
        FieldCatchPoint.highSupport(safety, alignment: alignment, shell: shell, release: release, seed: seed, goal: yardsToGoal)
            .atReceiver(width: catchWidth, sign: sign)
    }
}

/// Defenders who can still run down a receiver after he has beaten every pursuit angle.
struct OpenFieldChase {
    struct Deep {
        let player: Athlete
        let left: Bool
    }
    /// High safeties without another assignment on this snap.
    let deep: [Deep]
    let underneath: [ReceptionPursuer]
    let leftReceivers: Set<Int>
    let backID: Int

    /// The receiver has run past the first defender and the support angle, and the run ended at
    /// `yardsAfterCatch`. The next defender in pursuit order (the deep safety on his side, the other
    /// safety, then the free underneath defenders) finishes it only if he can physically reach that
    /// spot by the time the receiver gets there. The run itself never changes.
    func finisher(receiver: Athlete, excluded: Set<Int>, geometry: ThrowGeometry, flight: Double, firstContact: Int,
                  yardsAfterCatch: Int, shell: Coverage, release: Double, seed: UInt64, yardsToGoal: Int? = nil) -> Athlete? {
        let race = endOfRun(receiver: receiver, excluded: excluded, geometry: geometry, flight: flight, firstContact: firstContact,
                            yardsAfterCatch: yardsAfterCatch, shell: shell, release: release, seed: seed, yardsToGoal: yardsToGoal)
        return race.order.first { $0.distanceAtArrival(width: race.width, depth: race.end, flight: race.atFinish) <= 1 }?.defender
    }

    /// The defender credited with ending a run that stopped short of the goal: the finisher when one reaches the end spot
    /// in time, otherwise the pursuer nearest that spot when the receiver gets there, the first of them to reach him.
    /// `reached` says whether he got there in time. Only the credit is decided here; the run itself never changes.
    func tackler(receiver: Athlete, excluded: Set<Int>, geometry: ThrowGeometry, flight: Double, firstContact: Int,
                 yardsAfterCatch: Int, shell: Coverage, release: Double, seed: UInt64,
                 yardsToGoal: Int? = nil) -> (defender: Athlete, reached: Bool)? {
        let race = endOfRun(receiver: receiver, excluded: excluded, geometry: geometry, flight: flight, firstContact: firstContact,
                            yardsAfterCatch: yardsAfterCatch, shell: shell, release: release, seed: seed, yardsToGoal: yardsToGoal)
        let gaps = race.order.map { ($0.defender, $0.distanceAtArrival(width: race.width, depth: race.end, flight: race.atFinish)) }
        if let first = gaps.first(where: { $0.1 <= 1 }) { return (first.0, true) }
        return gaps.min { $0.1 < $1.1 }.map { ($0.0, false) }
    }

    /// The pursuers in order, and the end spot and the time the receiver gets there.
    private func endOfRun(receiver: Athlete, excluded: Set<Int>, geometry: ThrowGeometry, flight: Double, firstContact: Int,
                          yardsAfterCatch: Int, shell: Coverage, release: Double, seed: UInt64, yardsToGoal: Int?)
        -> (order: [ReceptionPursuer], width: Double, end: Double, atFinish: Double) {
        // The same side draw as the held-receiver help, so both see the receiver in one place.
        var side = RandomSource(seed: seed ^ 0x7b61d082c61b528f)
        let left = receiver.id == backID ? side.unit() < 0.5 : leftReceivers.contains(receiver.id)
        let width = geometry.lateralDistance * (left ? -1 : 1)
        var safeties = [ReceptionPursuer]()
        for (safety, landmark) in landmarks(shell: shell, release: release, seed: seed, yardsToGoal: yardsToGoal)
            where !excluded.contains(safety.player.id) {
            if safety.left == left { safeties.insert(landmark, at: 0) } else { safeties.append(landmark) }
        }
        let order = safeties + underneath.filter { !excluded.contains($0.defender.id) }
        let end = Double(geometry.airYards + yardsAfterCatch)
        let atFinish = flight + Self.runTime(receiver: receiver, firstContact: firstContact, yardsAfterCatch: yardsAfterCatch)
        return (order, width, end, atFinish)
    }

    /// Each free deep safety's spot and drop at the throw.
    func landmarks(shell: Coverage, release: Double, seed: UInt64, yardsToGoal: Int?) -> [(safety: Deep, pursuer: ReceptionPursuer)] {
        var spot = RandomSource(seed: seed ^ 0x2f9e6b1c84d07a35)
        return deep.map { safety in
            // Every safety draws his landmark, so one player's exclusion never moves another.
            let startingDepth = (shell == .press ? 10.5 : 7.5) + spot.unit() * 8.5
            let dropSpeed = 0.35 + 4 * spot.unit()
            let alignment = (safety.left ? -1.0 : 1.0) * (2 + spot.unit() * 10)
            return (safety, Self.startSpot(safety.player, width: alignment, startingDepth: startingDepth,
                                           dropSpeed: dropSpeed, release: release, yardsToGoal: yardsToGoal, fromHigh: true))
        }
    }

    /// A chaser's spot when the ball is thrown. With the goal line known he cannot have retreated
    /// beyond the end line, and once he reaches it he stops, as the catch-point safety does.
    static func startSpot(_ defender: Athlete, width: Double, startingDepth: Double, dropSpeed: Double, release: Double,
                          yardsToGoal: Int?, fromHigh: Bool) -> ReceptionPursuer {
        let drop = max(0, release - 0.35) * dropSpeed
        guard let yardsToGoal else {
            return ReceptionPursuer(defender: defender, width: width, depth: startingDepth + drop,
                                    depthSpeed: dropSpeed, fromHigh: fromHigh)
        }
        let held = FieldCatchPoint.helpLandmark(start: startingDepth, drop: drop, goal: yardsToGoal)
        return ReceptionPursuer(defender: defender, width: width, depth: held.depth,
                                depthSpeed: held.settled ? 0 : dropSpeed, fromHigh: fromHigh)
    }

    /// A receiver's full speed, on the same scale as every chaser's own top speed.
    static func topSpeed(_ receiver: Athlete) -> Double { 8.4 + (receiver.skills.speed - 65) * 0.035 }

    /// Seconds from the catch to the end of a run that broke a tackle. He accelerates to the first
    /// defender, loses a moment breaking free, then runs at full speed. Full speed is on the same
    /// scale as every chaser's own top speed, so screens and routes share one set of physics.
    static func runTime(receiver: Athlete, firstContact: Int, yardsAfterCatch: Int) -> Double {
        let top = topSpeed(receiver)
        let throughContact = Double(max(0, firstContact)) / max(3.0, top * 0.5) + 0.35
        return throughContact + Double(max(0, yardsAfterCatch - firstContact)) / top
    }
}

extension Formation {
    /// The safeties who can still chase after the catch. A box safety has committed to the run, and a
    /// safety carrying another route stays with it.
    func openFieldChase(help: ReceptionHelpAssignments, safetyDown: Bool, duties: CoverageDuties,
                        second: SecondRoute, rushing: Int?) -> OpenFieldChase {
        let deep = [9, 10].compactMap { slot -> OpenFieldChase.Deep? in
            let player = defense[slot]
            guard !(safetyDown && slot == 9), player.id != rushing, player.id != duties.short.id,
                  player.id != duties.outlet.id, player.id != second.defender.id else { return nil }
            return OpenFieldChase.Deep(player: player, left: slot == 9)
        }
        return OpenFieldChase(deep: deep, underneath: help.pursuers, leftReceivers: help.leftReceivers, backID: help.backID)
    }
}

extension Formation {
    /// Underneath zone defenders without another assignment on this snap. Man coverage
    /// leaves none free. Each one sits in his area at release.
    func receptionHelp(shell: Coverage, duties: CoverageDuties, second: SecondRoute, rushing: Int?,
                       bracket: ReceiverBracket?, seed: UInt64) -> ReceptionHelpAssignments {
        var locations = RandomSource(seed: seed ^ 0x1949ffda59ca7267)
        var zones = [ReceptionPursuer]()
        for slot in 4...6 where shell != .press {
            let player = defense[slot]
            guard player.id != rushing, player.id != bracket?.safety.id, player.id != duties.rotatingID,
                  player.id != second.defender.id, player.id != duties.short.id,
                  player.id != duties.deep.id, player.id != duties.outlet.id else { continue }
            // The outside hook widens inside the numbers. The middle hook stays
            // between the hashes. He can rally to a thrown ball from that area.
            let inside = slot == 6 && !personnel.nickel
            let offset = inside ? (locations.unit() - 0.5) * 6.0 : (3.0 + locations.unit() * 5.0) * (slot == 4 ? -1 : 1)
            let depth = (inside ? 4.0 : 3.0) + locations.unit() * (shell == .quarters ? 4.5 : 3.5)
            zones.append(ReceptionPursuer(defender: player, width: offset, depth: depth))
        }
        // The other underneath defenders are carrying receivers in the same short area, on their own stream (#439).
        var areas = RandomSource(seed: seed ^ 0x6b2e94d1c5a8f307)
        var carrying = [ReceptionPursuer]()
        for slot in 4...6 {
            let player = defense[slot]
            guard player.id != rushing, player.id != bracket?.safety.id, player.id != duties.rotatingID,
                  player.id != duties.deep.id, !zones.contains(where: { $0.defender.id == player.id }) else { continue }
            let inside = slot == 6 && !personnel.nickel
            let offset = inside ? (areas.unit() - 0.5) * 6.0 : (3.0 + areas.unit() * 5.0) * (slot == 4 ? -1 : 1)
            let depth = (inside ? 4.0 : 3.0) + areas.unit() * (shell == .quarters ? 4.5 : 3.5)
            carrying.append(ReceptionPursuer(defender: player, width: offset, depth: depth))
        }
        return ReceptionHelpAssignments(pursuers: zones, leftReceivers: [offense[7].id, offense[9].id], backID: back.id,
                                        carrying: carrying)
    }
}
